#!/bin/bash -x

# Check for index argument
if [ -z "$1" ]; then
    echo "Usage: $0 <VM_INDEX (e.g. 1 or 2)>"
    exit 1
fi

VM_INDEX="$1"
if ! [[ "$VM_INDEX" =~ ^[0-9]+$ ]]; then
    echo "Error: VM index must be a number."
    exit 1
fi

# Fixed values
BASE_IMG="noble-server-cloudimg-amd64.img"
QCOW_IMG="noble-server-cloudimg-amd64.qcow2"
RAW_IMG="noble-server-cloudimg-amd64.raw"

# Per-VM values
VM_DISK="noble-server-cloudimg-amd64-vm${VM_INDEX}.raw"
CLOUD_IMG="/tmp/ubuntu-cloudinit-vm${VM_INDEX}.img"
VM_IF_NUM=$((VM_INDEX * 10))  # macvtap10 for index=1, macvtap20 for index=2
VM_IF="macvtap${VM_IF_NUM}"
VM_MAC=$(printf "00:02:03:04:05:%02d" ${VM_IF_NUM})

# Downloads (one-time shared setup)
sudo apt -y install qemu-img mtools

echo "---Downloading required files---"
if [ ! -f hypervisor-fw ]; then
    wget https://github.com/cloud-hypervisor/rust-hypervisor-firmware/releases/download/0.5.0/hypervisor-fw
fi
if [ ! -f cloud-hypervisor ]; then
    wget https://github.com/cloud-hypervisor/cloud-hypervisor/releases/download/v47.0/cloud-hypervisor
    chmod u+x cloud-hypervisor
fi
if [ ! -f $BASE_IMG ]; then
    wget https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img -O $BASE_IMG
fi
if [ ! -f user-data ]; then
    wget https://raw.githubusercontent.com/cloud-hypervisor/cloud-hypervisor/main/test_data/cloud-init/ubuntu/local/user-data
fi
if [ ! -f meta-data ]; then
    wget https://raw.githubusercontent.com/cloud-hypervisor/cloud-hypervisor/main/test_data/cloud-init/ubuntu/local/meta-data
fi
if [ ! -f network-config ]; then
    wget https://raw.githubusercontent.com/cloud-hypervisor/cloud-hypervisor/main/test_data/cloud-init/ubuntu/local/network-config
fi

# Create base disk if not already
if [ ! -f $QCOW_IMG ]; then
    qemu-img create -b $BASE_IMG -F qcow2 -f qcow2 $QCOW_IMG 200G
fi
if [ ! -f $RAW_IMG ]; then
    qemu-img convert -p -f qcow2 -O raw $QCOW_IMG $RAW_IMG
fi

# Create per-VM disk
if [ ! -f $VM_DISK ]; then
    cp $RAW_IMG $VM_DISK
fi

# Create per-VM cloud-init image
echo "---Creating cloud-init image for VM$VM_INDEX---"
mkdosfs -n CIDATA -C $CLOUD_IMG 8192
mcopy -oi $CLOUD_IMG -s user-data ::/
mcopy -oi $CLOUD_IMG -s meta-data ::/
mcopy -oi $CLOUD_IMG -s network-config ::/


# Set up macvtap interface
HOST_INTERFACE=$(ip route get $(ip route | awk '/default/ {print $3}') | awk '{print $3}')
sudo ip link add link $HOST_INTERFACE name $VM_IF type macvtap
sudo ip link set $VM_IF address $VM_MAC up
sudo ip link show $VM_IF

TAP_INDEX=$(< /sys/class/net/$VM_IF/ifindex)
TAP_DEV="/dev/tap$TAP_INDEX"
sudo chown "$UID:$UID" "$TAP_DEV"

# Launch VM
echo "---Launching VM${VM_INDEX}---"
./cloud-hypervisor \
    --firmware ./CLOUDHV.fd \
    --disk path=$VM_DISK path=$CLOUD_IMG \
    --console off \
    --serial tty \
    --cpus boot=2 \
    --memory size=1024M \
    --net fd=173,mac=$VM_MAC 173<>$TAP_DEV