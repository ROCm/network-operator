#!/bin/bash -x

if [ -z "$1" ]; then
  echo "Usage: $0 <VM_INDEX>"
  exit 1
fi

VM_INDEX=$1  # 1 or 2

# Number of devices per VM
NUM_GPUS_PER_VM=4
NUM_NICS_PER_VM=4

CPU_NUM=160
#topology=<threads_per_core>:<cores_per_die>:<dies_per_package>:<packages>
TOPOLOGY="1:80:1:2"
AFFINITY='[0@[0],1@[1],2@[2],3@[3],4@[4],5@[5],6@[6],7@[7],8@[8],9@[9],10@[10],11@[11],12@[12],13@[13],14@[14],15@[15],16@[16],17@[17],18@[18],19@[19],20@[20],21@[21],22@[22],23@[23],24@[24],25@[25],26@[26],27@[27],28@[28],29@[29],30@[30],31@[31],32@[32],33@[33],34@[34],35@[35],36@[36],37@[37],38@[38],39@[39],40@[96],41@[97],42@[98],43@[99],44@[100],45@[101],46@[102],47@[103],48@[104],49@[105],50@[106],51@[107],52@[108],53@[109],54@[110],55@[111],56@[112],57@[113],58@[114],59@[115],60@[116],61@[117],62@[118],63@[119],64@[120],65@[121],66@[122],67@[123],68@[124],69@[125],70@[126],71@[127],72@[128],73@[129],74@[130],75@[131],76@[132],77@[133],78@[134],79@[135],80@[48],81@[49],82@[50],83@[51],84@[52],85@[53],86@[54],87@[55],88@[56],89@[57],90@[58],91@[59],92@[60],93@[61],94@[62],95@[63],96@[64],97@[65],98@[66],99@[67],100@[68],101@[69],102@[70],103@[71],104@[72],105@[73],106@[74],107@[75],108@[76],109@[77],110@[78],111@[79],112@[80],113@[81],114@[82],115@[83],116@[84],117@[85],118@[86],119@[87],120@[144],121@[145],122@[146],123@[147],124@[148],125@[149],126@[150],127@[151],128@[152],129@[153],130@[154],131@[155],132@[156],133@[157],134@[158],135@[159],136@[160],137@[161],138@[162],139@[163],140@[164],141@[165],142@[166],143@[167],144@[168],145@[169],146@[170],147@[171],148@[172],149@[173],150@[174],151@[175],152@[176],153@[177],154@[178],155@[179],156@[180],157@[181],158@[182],159@[183]]'
MEMORY_SIZE=512G

TAP0_MAC_FILE="/etc/cloud-hypervisor-mac-addr_ub24_vm$VM_INDEX"
TAP0_MAC_ADDRESS=$(cat "$TAP0_MAC_FILE")
TAP0_INTERFACE="macvtap$((VM_INDEX * 10))"
TAP0_INDEX=$(< /sys/class/net/${TAP0_INTERFACE}/ifindex)
TAP0_DEVICE="/dev/tap$TAP0_INDEX"

TAP1_MAC_ADDRESS="12:34:56:78:90:bc"
TAP1_INTERFACE="macvtap$(( VM_INDEX * 10 + 1 ))"
TAP1_INDEX=$(< "/sys/class/net/${TAP1_INTERFACE}/ifindex" )
TAP1_DEVICE="/dev/tap$TAP1_INDEX"

GPU_DEVICES=""
GPU_VID="1002"
GPU_PID="74a1"

#sudo rmmod ionic_rdma ionic
NIC_DEVICES=""
NIC_VID="1dd8"
NIC_PID="1003"


ALL_GPUS=()
while IFS= read -r LINE; do
  DEVICE=0000:$(echo "$LINE" | awk '{print $1}')
  ALL_GPUS+=("$DEVICE")
done < <(lspci -nn -d $GPU_VID:$GPU_PID | sort)
START_GPU=$(( (VM_INDEX - 1) * NUM_GPUS_PER_VM ))
END_GPU=$(( START_GPU + NUM_GPUS_PER_VM - 1 ))
VM_GPUS=("${ALL_GPUS[@]:$START_GPU:$NUM_GPUS_PER_VM}")


ALL_NICS=()
while IFS= read -r LINE; do
  DEVICE=0000:$(echo "$LINE" | awk '{print $1}')
  ALL_NICS+=("$DEVICE")
done < <(lspci -nn -d $NIC_VID:$NIC_PID | sort)
START_NIC=$(( (VM_INDEX - 1) * NUM_NICS_PER_VM ))
END_NIC=$(( START_NIC + NUM_NICS_PER_VM - 1 ))
VM_NICS=("${ALL_NICS[@]:$START_NIC:$NUM_NICS_PER_VM}")


echo "${VM_GPUS[@]}"
echo "${VM_NICS[@]}"

for VFIO_DEVICE in "${VM_GPUS[@]}"; do
        NUMA_NODE=$(sudo cat /sys/bus/pci/devices/${VFIO_DEVICE}/numa_node)
        ((NUMA_NODE++))
        GPU_DEVICES+=" path=/sys/bus/pci/devices/$VFIO_DEVICE,pci_segment=$NUMA_NODE,id=gpu_${VFIO_DEVICE} "
done


for VFIO_DEVICE in "${VM_NICS[@]}"; do
        NUMA_NODE=$(sudo cat /sys/bus/pci/devices/${VFIO_DEVICE}/numa_node)
        ((NUMA_NODE++))
        NIC_DEVICES+=" path=/sys/bus/pci/devices/$VFIO_DEVICE,pci_segment=$NUMA_NODE,id=nic_${VFIO_DEVICE} "
done


export RUST_BACKTRACE=full

rm -f /tmp/cloud-hypervisor*

./cloud-hypervisor --firmware ./CLOUDHV.fd --disk path=.//noble-server-cloudimg-amd64-vm$VM_INDEX.raw --console off --serial tty \
--log-file /tmp/cloud-hypervisor-$VM_INDEX.log -v \
--api-socket path=/tmp/cloud-hypervisor-$VM_INDEX.sock \
--cpus boot=$CPU_NUM,topology=$TOPOLOGY,affinity=$AFFINITY \
--memory size=0 \
--platform num_pci_segments=3 \
--memory-zone id=mem0,size=256G,host_numa_node=0,hugepages=on,hugepage_size=1073741824,prefault=on id=mem1,size=256G,host_numa_node=1,hugepages=on,hugepage_size=1073741824,prefault=on \
--numa guest_numa_id=0,cpus=[0-79],memory_zones=mem0,pci_segments=[0,1] guest_numa_id=1,cpus=[80-159],memory_zones=mem1,pci_segments=[2] \
--net fd=173,mac=$TAP0_MAC_ADDRESS 173<>$"$TAP0_DEVICE" fd=175,mac=$TAP1_MAC_ADDRESS 175<>$"$TAP1_DEVICE" \
--device $GPU_DEVICES \
$NIC_DEVICES
