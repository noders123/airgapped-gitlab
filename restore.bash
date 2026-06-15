#!/bin/bash

# עצירת הסקריפט באופן מיידי אם אחת הפקודות נכשלת
set -e

CONTAINER_NAME="gitlab"
# נתיב הגיבויים על ה-Host. הוא ממופה בתוך הקונטיינר אל /var/opt/gitlab/backups
BACKUP_DIR="./data/backups"
CONFIG_BACKUP_DIR="$BACKUP_DIR/config_backups"

echo "=== Starting GitLab Restore Process ==="

# --- בדיקות מקדימות ---
# שחזור אפשרי רק אל אותה גרסה ואותו סוג (CE/EE) של GitLab שבה נוצר הגיבוי.
# ודא שהקונטיינר רץ (docker compose up -d) לפני הרצת הסקריפט.
if ! docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
    echo "ERROR: Container '$CONTAINER_NAME' is not running. Start it first (docker compose up -d)."
    exit 1
fi

# --- 1. בחירת קובץ הגיבוי לשחזור ---
# ניתן להעביר את מזהה הגיבוי כארגומנט ראשון, אחרת ייבחר הגיבוי האחרון.
# שם קובץ הגיבוי הוא בפורמט: <TIMESTAMP>_<VERSION>_gitlab_backup.tar
# הפקודה gitlab-backup restore מצפה ל-BACKUP= ללא הסיומת "_gitlab_backup.tar".
if [ -n "$1" ]; then
    BACKUP_ID="$1"
else
    LATEST_BACKUP=$(ls -t "$BACKUP_DIR"/*_gitlab_backup.tar 2>/dev/null | head -n 1 || true)
    if [ -z "$LATEST_BACKUP" ]; then
        echo "ERROR: No backup files (*_gitlab_backup.tar) found in $BACKUP_DIR"
        exit 1
    fi
    BACKUP_ID=$(basename "$LATEST_BACKUP" "_gitlab_backup.tar")
fi

echo "Selected backup ID: $BACKUP_ID"
if [ ! -f "$BACKUP_DIR/${BACKUP_ID}_gitlab_backup.tar" ]; then
    echo "ERROR: Backup file '$BACKUP_DIR/${BACKUP_ID}_gitlab_backup.tar' not found."
    exit 1
fi

# --- 2. שחזור קובצי הקונפיגורציה והסודות ---
# קריטי במיוחד בשחזור על שרת/Instance חדש (Migration):
# gitlab-secrets.json מכיל את מפתחות ההצפנה. בלעדיו ערכים מוצפנים (2FA, משתני CI/CD,
# טוקנים) יישברו. gitlab.rb מכיל את ההגדרות. בשחזור על אותו Instance הקבצים כבר קיימים,
# אך משחזרים מהגיבוי כדי להבטיח התאמה מלאה לרגע יצירת הגיבוי.
echo ""
echo "Restoring configuration and secrets from backup..."
LATEST_SECRETS=$(ls -t "$CONFIG_BACKUP_DIR"/gitlab-secrets.json.* 2>/dev/null | head -n 1 || true)
LATEST_CONFIG=$(ls -t "$CONFIG_BACKUP_DIR"/gitlab.rb.* 2>/dev/null | head -n 1 || true)

if [ -n "$LATEST_SECRETS" ]; then
    echo "  -> Restoring secrets: $(basename "$LATEST_SECRETS")"
    cp "$LATEST_SECRETS" "./config/gitlab-secrets.json"
else
    echo "  -> WARNING: No gitlab-secrets.json backup found. Encrypted data (2FA/CI) may break."
fi

if [ -n "$LATEST_CONFIG" ]; then
    echo "  -> Restoring config: $(basename "$LATEST_CONFIG")"
    cp "$LATEST_CONFIG" "./config/gitlab.rb"
else
    echo "  -> WARNING: No gitlab.rb backup found. Using existing config."
fi

# החלת הקונפיגורציה לאחר שחזור הקבצים
echo "Reconfiguring GitLab to apply restored configuration..."
docker exec -t "$CONTAINER_NAME" gitlab-ctl reconfigure

# --- 3. עצירת התהליכים המחוברים למסד הנתונים ---
# יש לעצור את puma ו-sidekiq כדי שלא תהיה גישה ל-DB בזמן השחזור.
echo ""
echo "Stopping processes connected to the database (puma, sidekiq)..."
docker exec -t "$CONTAINER_NAME" gitlab-ctl stop puma
docker exec -t "$CONTAINER_NAME" gitlab-ctl stop sidekiq
# gitlab-ctl status מחזיר קוד יציאה שונה מאפס כשיש שירות במצב down (כמו puma/sidekiq שעצרנו).
# בלי "|| true" הדגל set -e היה עוצר כאן את הסקריפט לפני שלב השחזור עצמו.
docker exec -t "$CONTAINER_NAME" gitlab-ctl status || true

# --- 4. הרצת השחזור ---
# שים לב: השחזור מוחק את הטבלאות הקיימות במסד הנתונים ומחליף אותן בנתוני הגיבוי.
# force=yes מדלג על שאלות האישור האינטראקטיביות (מתאים לסקריפט אוטומטי).
echo ""
echo "Restoring GitLab data (DB, Repositories, Uploads)..."
echo "WARNING: This will overwrite the current GitLab data!"
docker exec -t "$CONTAINER_NAME" gitlab-backup restore BACKUP="$BACKUP_ID" force=yes

# --- 5. הפעלה מחדש של התהליכים שעצרנו ובדיקות תקינות ---
# חשוב: gitlab-ctl stop משאיר את puma ו-sidekiq במצב "down" באופן מתמשך.
# docker restart לבדו לא יחזיר אותם לפעולה ויתקבל HTTP 502 ("Waiting for GitLab to boot").
# לכן יש להפעיל אותם במפורש מחדש.
echo ""
echo "Starting the processes we stopped (puma, sidekiq)..."
docker exec -t "$CONTAINER_NAME" gitlab-ctl start puma
docker exec -t "$CONTAINER_NAME" gitlab-ctl start sidekiq

echo "Reconfiguring and restarting GitLab..."
docker exec -t "$CONTAINER_NAME" gitlab-ctl reconfigure
docker exec -t "$CONTAINER_NAME" gitlab-ctl restart

echo "Waiting for GitLab to come back up..."
sleep 30

echo "Current service status:"
docker exec -t "$CONTAINER_NAME" gitlab-ctl status || true

echo "Running integrity checks..."
docker exec -t "$CONTAINER_NAME" gitlab-rake gitlab:check SANITIZE=true || true

echo "=== GitLab Restore Completed ==="
echo "Note: It may take a few minutes until the web interface is fully available."
