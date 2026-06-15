# GitLab (Docker Compose)

Self-hosted GitLab CE running via Docker Compose, with helper scripts for setup, backup, restore, and copying backups off-box.

Config, logs, and data are bind-mounted from `./config`, `./logs`, and `./data`.

## Initial Setup

```bash
./setup_dirs.bash        # create config/ logs/ data/ directories
./setup_ssl.bash         # generate a self-signed TLS certificate (edit GITLAB_IP inside first)
docker compose up -d     # start GitLab
```

The image version is pinned in `docker-compose.yaml` (`gitlab/gitlab-ce:18.11.3-ce.0`). Backups can only be restored into the **same version**, so keep this tag consistent across instances.

### Importent commands
```
sudo docker exec -it gitlab grep 'Password:' /etc/gitlab/initial_root_password
```

## Backup

```bash
./backup.bash
```

Runs the official `gitlab-backup create` (DB, repositories, uploads) and also copies the critical `gitlab.rb` and `gitlab-secrets.json` into `./data/backups/config_backups/`. Backups older than 7 days are pruned. The container must be running.

## Restore

```bash
./restore.bash                  # restore the latest backup
./restore.bash <BACKUP_ID>      # restore a specific backup, e.g. 1781447741_2026_06_14_18.11.3
```

The container must be running first (`docker compose up -d`). The script restores secrets/config, stops `puma`/`sidekiq`, restores the data, then restarts the services and runs an integrity check.

> ⚠️ **Destructive:** this overwrites the current database and repositories with the backup contents.

## Copy a Backup Elsewhere

```bash
./copy_backup.bash <DEST_DIR>               # copy the latest backup set
./copy_backup.bash <DEST_DIR> <BACKUP_ID>   # copy a specific backup
```

Copies a **complete restore set** — the data `.tar` plus `gitlab-secrets.json` and `gitlab.rb` — into `<DEST_DIR>/data/backups/`, ready to be restored on another machine.

## Restoring on a Different Instance (Migration)

1. New VM: same `docker-compose.yaml` (same image version), then `docker compose up -d`.
2. Copy the full backup set across (use `copy_backup.bash`) into `./data/backups/` — including `config_backups/`.
3. Run `./restore.bash <BACKUP_ID>`.

> ⚠️ The data `.tar` does **not** contain `gitlab-secrets.json`. Without the original secrets file, encrypted data (2FA, CI/CD variables, tokens) silently breaks. Always bring `config_backups/` along.

## Files

| File | Purpose |
|------|---------|
| `docker-compose.yaml` | GitLab service definition |
| `docker-compose.yaml.ldap` | Variant with LDAP/AD integration |
| `gitlab.rb` | Example LDAP configuration snippet |
| `setup_dirs.bash` | Create bind-mount directories |
| `setup_ssl.bash` | Generate self-signed TLS cert |
| `backup.bash` | Create a backup |
| `restore.bash` | Restore a backup |
| `copy_backup.bash` | Copy a backup set to another location |
