#!/bin/bash

COMPARTMENT_ID="ocid1.tenancy.oc1..aaaaaaaaazjfz4uv4zhlfdbl4pmkhqn7spcrd7k6c3ci4cduycwg6525oi6cq"
SUBNET_ID="ocid1.subnet.oc1.ap-mumbai-1.aaaaaaaaaekoylnpzwmmapluzsiplwwlkaai52x6hf12rvse7ysyb7cm7j3zq"
IMAGE_ID="ocid1.image.oc1.ap-mumbai-1.aaaaaaaa4sogqgbnshyvaejsymmzrq424rjlxzp2rdmmi3dftvd4tiqvoifq"

# Stop automatically if openbot-server already exists
EXISTING=$(oci compute instance list \
  --compartment-id "$COMPARTMENT_ID" \
  --display-name "openbot-server" \
  --query 'data[?"lifecycle-state"!=`TERMINATED`].id | [0]' \
  --raw-output \
  --debug)

if [ -n "$EXISTING" ] && [ "$EXISTING" != "None" ]; then
  echo "SUCCESS: openbot-server already exists ($EXISTING). Skipping."
  exit 0
fi

# Change ocpus/memoryInGBs to 2 and 12 if you want to wait directly for 12 GB
oci compute instance launch \
  --availability-domain "CZAJ:AP-MUMBAI-1-AD-1" \
  --compartment-id "$COMPARTMENT_ID" \
  --shape "VM.Standard.A1.Flex" \
  --shape-config '{"ocpus":1,"memoryInGBs":6}' \
  --display-name "openbot-server" \
  --image-id "$IMAGE_ID" \
  --subnet-id "$SUBNET_ID" \
  --assign-public-ip true \
  --ssh-authorized-keys-file "./ssh_key.pub"
