#!/usr/bin/env bash
# Write openbalena-values.yaml: every password, key and certificate the chart needs.
# Usage: gen-values.sh <domain> <email>   (email: admin login and Let's Encrypt)
set -euo pipefail
umask 077

[ $# -eq 2 ] || { echo "usage: $0 <domain> <email>" >&2; exit 1; }
domain=$1 email=$2 out=openbalena-values.yaml days=3650
[[ $domain =~ ^[a-z0-9.-]+$ ]] || { echo "not a domain: $domain" >&2; exit 1; }
[[ $email =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+$ ]] || { echo "not an email: $email" >&2; exit 1; }
# new secrets would lock out every registered device
[ ! -e "$out" ] || { echo "$out exists, not overwriting it" >&2; exit 1; }

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
rand() { openssl rand -hex "${1:-16}"; }

# ca <name>, then cert <name> <ca> <host>: a server certificate signed by that CA
ca() {
  printf '[req]\ndistinguished_name=dn\nprompt=no\nx509_extensions=ext\n[dn]\nCN=%s\n[ext]\nbasicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign,cRLSign\nsubjectKeyIdentifier=hash\n' \
    "$1.$domain" > "$dir/ca.cnf"
  openssl req -x509 -newkey rsa:4096 -nodes -sha256 -days $days -config "$dir/ca.cnf" \
    -keyout "$dir/$1.key" -out "$dir/$1.crt" 2>/dev/null
}
cert() {
  printf 'basicConstraints=CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nsubjectAltName=DNS:%s\n' \
    "$3" > "$dir/ext.cnf"
  openssl req -newkey rsa:4096 -nodes -subj "/CN=$3" -keyout "$dir/$1.key" -out "$dir/$1.csr" 2>/dev/null
  openssl x509 -req -sha256 -days $days -in "$dir/$1.csr" -CA "$dir/$2.crt" -CAkey "$dir/$2.key" \
    -set_serial "0x$(rand 15)" -extfile "$dir/ext.cnf" -out "$dir/$1.crt" 2>/dev/null
}

echo "making certificates, this can take a minute..." >&2
ca root-ca; cert root-cert root-ca "*.$domain"
ca vpn-ca; cert vpn-cert vpn-ca "vpn.$domain"
openssl ecparam -name prime256v1 -genkey -noout -out "$dir/api-cert.key"
openssl req -x509 -new -sha256 -days $days -key "$dir/api-cert.key" -subj "/CN=api.$domain" -out "$dir/api-cert.crt"
openssl dhparam -out "$dir/vpn-dh.pem" 2048 2>/dev/null

{
  cat <<YAML
global:
  hostname: "$domain"
  email: "$email"
  password: "$(rand)"
  db:
    user: "docker"
    password: "$(rand)"
  s3:
    accesskey: "$(rand)"
    secretkey: "$(rand)"
  keys:
    cookie-secret: "$(rand)"
    jwt-secret: "$(rand)"
    service-api-key: "$(rand)"
    api-vpn-service-api-key: "$(rand)"
    registry-secret-key: "$(rand)"
    token-auth-builder-token: "$(rand 32)"
remote:
  cookie-secret: "$(rand)"
issuers:
  acme:
    email: "$email"
haproxy:
  controller:
    service:
      httpPorts: # Let's Encrypt checks the domain on port 80
        - port: 80
          targetPort: http
certs:
YAML
  for f in root-ca.crt root-cert.crt root-cert.key api-cert.crt api-cert.key vpn-ca.crt vpn-cert.crt vpn-cert.key vpn-dh.pem; do
    echo "  $f: |"
    sed 's/^/    /' "$dir/$f"
  done
} > "$dir/values.yaml"
mv "$dir/values.yaml" "$out"
echo "wrote $out. Keep a backup: a new one locks out every registered device." >&2
