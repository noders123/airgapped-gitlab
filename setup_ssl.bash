#!/usr/bin/env bash
set -euo pipefail

SSL_DIR="./config/ssl"
CERT_FILE="${SSL_DIR}/gitlab-server.crt"
KEY_FILE="${SSL_DIR}/gitlab-server.key"

# Change these to match your environment
GITLAB_IP="192.168.94.20"
VALID_DAYS="3650"

mkdir -p "${SSL_DIR}"

if [[ -f "${CERT_FILE}" && -f "${KEY_FILE}" ]]; then
    echo "SSL certificate already exists:"
    echo "  ${CERT_FILE}"
    echo "  ${KEY_FILE}"
    echo "Nothing to do."
    exit 0
fi

echo "Generating self-signed certificate..."

openssl req \
    -x509 \
    -nodes \
    -newkey rsa:4096 \
    -sha256 \
    -days "${VALID_DAYS}" \
    -keyout "${KEY_FILE}" \
    -out "${CERT_FILE}" \
    -subj "/CN=${GITLAB_IP}" \
    -addext "subjectAltName=IP:${GITLAB_IP}"

chmod 600 "${KEY_FILE}"
chmod 644 "${CERT_FILE}"

echo
echo "Created:"
echo "  ${CERT_FILE}"
echo "  ${KEY_FILE}"
echo
echo "Certificate details:"
openssl x509 -in "${CERT_FILE}" -noout -subject -issuer -dates