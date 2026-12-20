#!/bin/bash
export SUPPRESS_LABEL_WARNING=True

COMPARTMENT_ID=$(grep '^tenancy=' ~/.oci/config | cut -d'=' -f2)

AD=$(oci iam availability-domain list \
  --compartment-id "$COMPARTMENT_ID" \
  --query 'data[0].name' \
  --raw-output)

SUBNET_ID=$(oci network subnet list \
  --compartment-id "$COMPARTMENT_ID" \
  --all \
  --query 'data[0].id' \
  --raw-output)

IMAGE_ID=$(oci compute image list \
  --compartment-id "$COMPARTMENT_ID" \
  --operating-system "Canonical Ubuntu" \
  --shape "VM.Standard.A1.Flex" \
  --sort-by TIMECREATED \
  --sort-order DESC \
  --query 'data[0].id' \
  --raw-output)

EXISTING=$(oci compute instance list \
  --compartment-id "$COMPARTMENT_ID" \
  --display-name "openbot-server" \
  --query 'data[?"lifecycle-state"!=`TERMINATED`].id | [0]' \
  --raw-output)

if [ -n "$EXISTING" ] && [ "$EXISTING" != "None" ]; then
  echo "SUCCESS: openbot-server already exists ($EXISTING). Skipping."
  exit 0
fi

try_launch() {
  local OCPU=$1
  local RAM=$2
  echo "Trying ${OCPU} OCPU / ${RAM} GB RAM..."

  OUTPUT=$(oci compute instance launch \
    --availability-domain "$AD" \
    --compartment-id "$COMPARTMENT_ID" \
    --shape "VM.Standard.A1.Flex" \
    --shape-config "{\"ocpus\":${OCPU},\"memoryInGBs\":${RAM}}" \
    --display-name "openbot-server" \
    --image-id "$IMAGE_ID" \
    --subnet-id "$SUBNET_ID" \
    --assign-public-ip true \
    --ssh-authorized-keys-file "./ssh_key.pub" 2>&1)

  echo "$OUTPUT"

  if echo "$OUTPUT" | grep -q '"lifecycle-state"'; then
    INSTANCE_ID=$(echo "$OUTPUT" | grep -oE 'ocid1\.instance\.[^"]+' | head -n 1)
    sleep 20
    PUBLIC_IP=$(oci compute instance list-vnics \
      --instance-id "$INSTANCE_ID" \
      --query 'data[0]."public-ip"' \
      --raw-output 2>/dev/null || echo "Check Oracle Console")

    export INSTANCE_ID PUBLIC_IP OCPU RAM
    python3 - <<'EOF'
import os, smtplib
from email.message import EmailMessage

user = os.environ.get("GMAIL_ADDRESS")
pw = os.environ.get("GMAIL_APP_PASSWORD")
if user and pw:
    msg = EmailMessage()
    msg["Subject"] = "OCI ARM Server Ready: openbot-server"
    msg["From"] = user
    msg["To"] = user
    msg.set_content(
        f"Your Oracle Cloud ARM server (openbot-server) is ready!\n\n"
        f"Shape: {os.environ.get('OCPU')} OCPU / {os.environ.get('RAM')} GB RAM\n"
        f"Public IP: {os.environ.get('PUBLIC_IP')}\n"
        f"Instance ID: {os.environ.get('INSTANCE_ID')}\n\n"
        f"Connect from PowerShell:\n"
        f'ssh -i "$env:USERPROFILE\\Downloads\\openbot_key" ubuntu@{os.environ.get("PUBLIC_IP")}\n\n'
        f"Remember to disable the GitHub Actions workflow now!"
    )
    with smtplib.SMTP_SSL("smtp.gmail.com", 465) as s:
        s.login(user, pw)
        s.send_message(msg)
    print("Email alert sent!")
EOF
    echo "SUCCESS: openbot-server created! IP: $PUBLIC_IP"
    exit 0
  fi

  if echo "$OUTPUT" | grep -q 'TooManyRequests'; then
    echo "Rate limited (429). Backing off for 3 minutes..."
    sleep 180
    return 2
  fi

  return 1
}

# Loop for 25 minutes per run
END_TIME=$((SECONDS + 1500))
while [ $SECONDS -lt $END_TIME ]; do
  try_launch 2 12
  [ $? -eq 2 ] && continue

  sleep 10

  try_launch 1 6
  [ $? -eq 2 ] && continue

  sleep 60
done
