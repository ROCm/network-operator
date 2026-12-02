#!/bin/bash -x

COUNTER=0
NIC_COUNTER=0
i=0

echo "--- Creating Hugepages ---"
sudo echo 512 | sudo tee /sys/devices/system/node/node0/hugepages/hugepages-1048576kB/nr_hugepages
sudo echo 512 | sudo tee /sys/devices/system/node/node1/hugepages/hugepages-1048576kB/nr_hugepages
for i in /sys/devices/system/node/node*/hugepages/hugepages-1048576kB/nr_hugepages; do echo "$i: $(cat $i)"; done


echo "---Probing VFIO drivers---"
sudo modprobe vfio_iommu_type1 allow_unsafe_interrupts
sudo modprobe vfio_pci
sudo bash -c "echo 1 > /sys/module/vfio_iommu_type1/parameters/allow_unsafe_interrupts"


GPU_VID="1002"
GPU_PID="74a1"

NIC_VID="1dd8"
NIC_PID="1003"


ALL_GPUS=()
while IFS= read -r LINE; do
    DEVICE=0000:$(echo "$LINE" | awk '{print $1}')
    ALL_GPUS+=("$DEVICE")
done < <(lspci -nn -d $GPU_VID:$GPU_PID | sort)

ALL_NICS=()
while IFS= read -r LINE; do
    DEVICE=0000:$(echo "$LINE" | awk '{print $1}')
    ALL_NICS+=("$DEVICE")
done < <(lspci -nn -d $NIC_VID:$NIC_PID | sort)

echo "GPUs: ${ALL_GPUS[@]}"
echo "NICs: ${ALL_NICS[@]}"

# Load VFIO PCI-driver on GPU (MI300X) devices, if not done already
for VFIO_DEVICE in "${ALL_GPUS[@]}"; do
    # Check if vfio-pci is bound
    VFIO_DRIVER=$(lspci -k -s "$VFIO_DEVICE" | grep -i vfio-pci | awk '{print $5}')
    if [ "$VFIO_DRIVER" == "vfio-pci" ]; then
        echo "VFIO driver is already loaded for GPU (MI300X) device $VFIO_DEVICE"
    else
        if [ $COUNTER -eq 0 ]; then
            sudo bash -c "echo $GPU_VID $GPU_PID > /sys/bus/pci/drivers/vfio-pci/new_id"
        fi
        echo "VFIO driver loaded for GPU (MI300X) device $VFIO_DEVICE"
    fi
    # Check if IOMMU entry found for each GPU (VFIO device)
    IOMMU_GROUP=$(readlink -f /sys/bus/pci/devices/${VFIO_DEVICE}/iommu_group | awk -F '/' '{print $NF}')
    if [ -e "/dev/vfio/$IOMMU_GROUP" ]; then
        sudo chown "$UID:$UID" /dev/vfio/$IOMMU_GROUP
    else
        echo "Error: IOMMU entry not found for MI300X Device: $VFIO_DEVICE, IOMMU Group: $IOMMU_GROUP"
        exit 1
    fi
    ((COUNTER++))
done

# Binding VFIO-PCI driver on NIC devices
for VFIO_DEVICE in "${ALL_NICS[@]}"; do
    # Check if vfio-pci is bound
    VFIO_DRIVER=$(lspci -k -s "$VFIO_DEVICE" | grep -i vfio-pci | awk '{print $5}')
    if [ "$VFIO_DRIVER" == "vfio-pci" ]; then
        echo "VFIO driver is already loaded for NIC device $VFIO_DEVICE"
    else
        sudo bash -c "echo $VFIO_DEVICE > /sys/bus/pci/devices/$VFIO_DEVICE/driver/unbind"
        if [ $NIC_COUNTER -eq 0 ]; then
            sudo bash -c "echo $NIC_VID $NIC_PID > /sys/bus/pci/drivers/vfio-pci/new_id"
        else
            sudo bash -c "echo $VFIO_DEVICE > /sys/bus/pci/drivers/vfio-pci/bind"
        fi
        echo "VFIO driver loaded for NIC device $VFIO_DEVICE"
    fi
    # Check if IOMMU entry found for each NIC (VFIO device)
    IOMMU_GROUP=$(readlink -f /sys/bus/pci/devices/${VFIO_DEVICE}/iommu_group | awk -F '/' '{print $NF}')
    if [ -e "/dev/vfio/$IOMMU_GROUP" ]; then
        sudo chown "$UID:$UID" /dev/vfio/$IOMMU_GROUP
    else
        echo "Error: IOMMU entry not found for AINIC Device: $VFIO_DEVICE, IOMMU Group: $IOMMU_GROUP"
        exit 1
    fi
    ((NIC_COUNTER++))
done
