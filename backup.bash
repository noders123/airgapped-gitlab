#!/bin/bash

# עצירת הסקריפט באופן מיידי אם אחת הפקודות נכשלת
set -e

CONTAINER_NAME="gitlab"
# נתיב מקומי על השרת המארח שבו נשמור את קובצי ההגדרות (שנה לפי המבנה שלך)
CONFIG_BACKUP_DIR="./data/backups/config_backups"

echo "=== Starting GitLab Backup Process ==="

# 1. יצירת תיקיית גיבוי עבור קובצי הקונפיגורציה (אם לא קיימת)
mkdir -p "$CONFIG_BACKUP_DIR"

# 2. הרצת פקודת הגיבוי הרשמית של GitLab בתוך הקונטיינר
echo "Generating GitLab data backup (DB, Repositories, Uploads)..."
docker exec -t $CONTAINER_NAME gitlab-backup create

# 3. גיבוי קובצי הקונפיגורציה והסודות מה-Host
# קבצים אלו קריטיים כדי להצליח לשחזר את השרת מאפס בעתיד
echo "Backing up GitLab configuration and secrets..."
TIMESTAMP=$(date +%Y_%m_%d_%H%M%S)

if [ -f "./config/gitlab.rb" ]; then
    cp "./config/gitlab.rb" "$CONFIG_BACKUP_DIR/gitlab.rb.$TIMESTAMP"
fi

if [ -f "./config/gitlab-secrets.json" ]; then
    cp "./config/gitlab-secrets.json" "$CONFIG_BACKUP_DIR/gitlab-secrets.json.$TIMESTAMP"
fi

echo "Configuration files backed up to: $CONFIG_BACKUP_DIR"

# 4. ניקוי קובצי קונפיגורציה ישנים (שמירה של 7 ימים אחורה בלבד כמו ה-Data)
echo "Cleaning up configuration backups older than 7 days..."
find "$CONFIG_BACKUP_DIR" -type f -mtime +7 -delete

echo "=== GitLab Backup Completed Successfully ==="