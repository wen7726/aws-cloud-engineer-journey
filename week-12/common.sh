# Sourced by the other scripts: exports the Terraform variables without writing secrets to the repo.
: "${ALERT_EMAIL:?Set ALERT_EMAIL to the address that should receive alarm emails}"
cd "$(dirname "${BASH_SOURCE[0]}")"
export TF_VAR_alert_email="$ALERT_EMAIL"
export TF_VAR_allowed_cidr="$(curl -fsS https://checkip.amazonaws.com | tr -d '\n')/32"
[ -f .app-secret ] || openssl rand -hex 16 > .app-secret   # ignored by Git
export TF_VAR_app_secret="$(cat .app-secret)"
export AWS_REGION=us-east-1
