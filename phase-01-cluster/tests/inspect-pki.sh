#!/usr/bin/env bash
# Lists every certificate kubeadm created, who it identifies and when it expires.
# Runs as root ON cp1.
set -euo pipefail
PKI=/etc/kubernetes/pki

printf "%-38s %-32s %s\n" "CERTIFICATE" "SUBJECT" "EXPIRES"
find "$PKI" -name '*.crt' -print0 | sort -z | while IFS= read -r -d '' crt; do
  subject=$(openssl x509 -in "$crt" -noout -subject -nameopt compat \
    | sed 's/^subject=//')
  expires=$(openssl x509 -in "$crt" -noout -enddate | cut -d= -f2)
  printf "%-38s %-32s %s\n" "${crt#"$PKI"/}" "$subject" "$expires"
done

echo
echo "Names the API server certificate is valid for (SANs):"
openssl x509 -in "$PKI/apiserver.crt" -noout -ext subjectAltName

echo
echo "Identity inside the admin kubeconfig:"
grep 'client-certificate-data' /etc/kubernetes/admin.conf | awk '{print $2}' \
  | base64 -d | openssl x509 -noout -subject

echo
kubeadm certs check-expiration

