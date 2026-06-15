#!/bin/bash

# עצירת הסקריפט באופן מיידי אם אחת הפקודות נכשלת
set -e

# נתיב הגיבויים המקומי (התוצר של backup.bash)
BACKUP_DIR="./data/backups"
CONFIG_BACKUP_DIR="$BACKUP_DIR/config_backups"

# --- שימוש ---
# ./copy_backup.bash <DEST_DIR> [BACKUP_ID]
#   DEST_DIR   - יעד ההעתקה (תיקייה מקומית, כונן מחובר, NFS וכו'). חובה.
#   BACKUP_ID  - מזהה גיבוי ספציפי. אם לא צוין, יועתק הגיבוי האחרון.
#
# הסקריפט מעתיק "חבילת שחזור" מלאה: קובץ ה-tar של הנתונים + קובצי הסודות
# וההגדרות (gitlab-secrets.json, gitlab.rb). שלושתם נחוצים לשחזור על Instance חדש.

DEST_DIR="$1"
BACKUP_ID="$2"

if [ -z "$DEST_DIR" ]; then
    echo "ERROR: Missing destination directory."
    echo "Usage: ./copy_backup.bash <DEST_DIR> [BACKUP_ID]"
    exit 1
fi

echo "=== Starting GitLab Backup Copy ==="

# --- 1. בחירת קובץ הגיבוי להעתקה ---
if [ -z "$BACKUP_ID" ]; then
    LATEST_BACKUP=$(ls -t "$BACKUP_DIR"/*_gitlab_backup.tar 2>/dev/null | head -n 1 || true)
    if [ -z "$LATEST_BACKUP" ]; then
        echo "ERROR: No backup files (*_gitlab_backup.tar) found in $BACKUP_DIR"
        exit 1
    fi
    BACKUP_ID=$(basename "$LATEST_BACKUP" "_gitlab_backup.tar")
fi

TAR_FILE="$BACKUP_DIR/${BACKUP_ID}_gitlab_backup.tar"
if [ ! -f "$TAR_FILE" ]; then
    echo "ERROR: Backup file '$TAR_FILE' not found."
    exit 1
fi
echo "Selected backup ID: $BACKUP_ID"

# --- 2. הכנת מבנה התיקיות ביעד ---
# שומרים על אותו מבנה ש-restore.bash מצפה לו: data/backups + data/backups/config_backups
DEST_BACKUP_DIR="$DEST_DIR/data/backups"
DEST_CONFIG_DIR="$DEST_BACKUP_DIR/config_backups"
mkdir -p "$DEST_CONFIG_DIR"

# --- 3. העתקת קובץ הנתונים ---
# cp -p שומר על ההרשאות וחותמות הזמן (חשוב במיוחד עבור gitlab-secrets.json עם הרשאות 0600).
echo "Copying data backup: $(basename "$TAR_FILE")"
cp -p "$TAR_FILE" "$DEST_BACKUP_DIR/"

# --- 4. העתקת קובצי הסודות וההגדרות ---
# בלי קובץ הסודות שחזור על Instance חדש יישבר (2FA, משתני CI/CD, טוקנים).
LATEST_SECRETS=$(ls -t "$CONFIG_BACKUP_DIR"/gitlab-secrets.json.* 2>/dev/null | head -n 1 || true)
LATEST_CONFIG=$(ls -t "$CONFIG_BACKUP_DIR"/gitlab.rb.* 2>/dev/null | head -n 1 || true)

if [ -n "$LATEST_SECRETS" ]; then
    echo "Copying secrets: $(basename "$LATEST_SECRETS")"
    cp -p "$LATEST_SECRETS" "$DEST_CONFIG_DIR/"
else
    echo "WARNING: No gitlab-secrets.json backup found! Restore on a new instance will break encrypted data."
fi

if [ -n "$LATEST_CONFIG" ]; then
    echo "Copying config: $(basename "$LATEST_CONFIG")"
    cp -p "$LATEST_CONFIG" "$DEST_CONFIG_DIR/"
else
    echo "WARNING: No gitlab.rb backup found."
fi

echo ""
echo "=== Backup Copy Completed Successfully ==="
echo "Copied to: $DEST_BACKUP_DIR"
echo "Contents:"
ls -la "$DEST_BACKUP_DIR"
echo "  config_backups/:"
ls -la "$DEST_CONFIG_DIR"
