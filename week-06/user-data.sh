#!/bin/bash
set -euxo pipefail
dnf install -y python3 python3-pip
pip3 install flask==3.0.3
mkdir -p /opt/property-api
cat > /opt/property-api/app.py <<'PYEOF'
from flask import Flask, jsonify

app = Flask(__name__)
PROPERTIES = [
    {"L_ListingID": "R100234", "L_City": "Sacramento", "L_SystemPrice": 450000},
    {"L_ListingID": "R100235", "L_City": "Fresno", "L_SystemPrice": 395000},
    {"L_ListingID": "R100236", "L_City": "Sacramento", "L_SystemPrice": 299000},
]

@app.get("/health")
def health():
    return jsonify(status="ok")

@app.get("/properties")
def properties():
    return jsonify(PROPERTIES)

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8080)
PYEOF
cat > /etc/systemd/system/property-api.service <<'EOF'
[Unit]
Description=PropertyLite API
After=network-online.target
[Service]
WorkingDirectory=/opt/property-api
ExecStart=/usr/bin/python3 /opt/property-api/app.py
Restart=always
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now property-api
