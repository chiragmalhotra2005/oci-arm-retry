#!/bin/bash

# Read your exact Tenancy/Compartment ID directly from the working OCI config
COMPARTMENT_ID=$(grep '^tenancy=' ~/.oci/config | cut -d'=' -f2)

# Automatically fetch your account's Availability Domain, Subnet, and Ubuntu ARM Image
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

# Stop automatically if openbot-server already exists
EXISTING=$(oci compute instance list \
  --compartment-id "$COMPARTMENT_ID" \
  --display-name "openbot-server" \
  --query 'data[?"lifecycle-state"!=`TERMINATED`].id | [0]' \
  --raw-output)

if [ -n "$EXISTING" ] && [ "$EXISTING" != "None" ]; then
  echo "SUCCESS: openbot-server already exists ($EXISTING). Skipping."
  exit 0
fi

# Launch ARM instance (change ocpus/memoryInGBs to 2 and 12 if you want 12 GB)
oci compute instance launch \
  --availability-domain "$AD" \
  --compartment-id "$COMPARTMENT_ID" \
  --shape "VM.Standard.A1.Flex" \
  --shape-config '{"ocpus":1,"memoryInGBs":6}' \
  --display-name "openbot-server" \
  --image-id "$IMAGE_ID" \
  --subnet-id "$SUBNET_ID" \
  --assign-public-ip true \
  --ssh-authorized-keys-file "./ssh_key.pub"
