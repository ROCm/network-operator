#!/bin/bash -x
# Generate a random MAC address for host bridge macvtap11 NIC.
# Assign MAC address
TAP1_MAC_FILE="/etc/cloud-hypervisor-mac-addr_ub24_vm1"
if [ -z "$1" ]; then
    if [ ! -f "$TAP1_MAC_FILE" ]; then
        # Generate a random MAC address
        TAP1_MAC_ADDRESS=$(printf '12:34:%02x:%02x:%02x:%02x\n' $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)) $((RANDOM%256)))
        # Save the MAC address to a file
        sudo bash -c "echo $TAP1_MAC_ADDRESS > $TAP1_MAC_FILE"
    else
        # Read the MAC address from the file
        TAP1_MAC_ADDRESS=$(cat "$TAP1_MAC_FILE")
    fi
else
    # hardcode the MAC address
    TAP1_MAC_ADDRESS="$1"
fi

# Create a host bridge macvtap11 NIC (was macvtap0)
TAP1_INTERFACE="macvtap10"
sudo ip link delete $TAP1_INTERFACE || true
HOST_INTERFACE=$(ip route get $(ip route | awk '/default/ {print $3}') | awk '{print $3}')
sudo ip link add link $HOST_INTERFACE name $TAP1_INTERFACE type macvtap
sudo ip link set $TAP1_INTERFACE address $TAP1_MAC_ADDRESS up
sudo ip link show $TAP1_INTERFACE
TAP1_INDEX=$(< /sys/class/net/$TAP1_INTERFACE/ifindex)
TAP1_DEVICE="/dev/tap$TAP1_INDEX"
sudo chown "$UID:$UID" "$TAP1_DEVICE"

# Create a host and guest peer-peer vnet and bridge to macvtap12 NIC (was macvtap1).
TAP2_MAC_ADDRESS="12:34:56:78:90:ab"
TAP2_INTERFACE="macvtap11"
sudo ip link delete veth10 || true
gudo ip link delete veth11 || true
sudo ip link add veth10 type veth peer name veth11
sudo ip link set veth10 up
sudo ip link set veth11 up
sudo ip addr add 192.168.11.1/24 dev veth11 # The IP address in Guest VM is 192.168.11.3
sudo ip link delete $TAP2_INTERFACE || true
sudo ip link add link veth10 name $TAP2_INTERFACE type macvtap
sudo ip link set $TAP2_INTERFACE address $TAP2_MAC_ADDRESS up
sudo ip link show $TAP2_INTERFACE
TAP2_INDEX=$(< /sys/class/net/$TAP2_INTERFACE/ifindex)
TAP2_DEVICE="/dev/tap$TAP2_INDEX"
sudo chown "$UID:$UID" "$TAP2_DEVICE"