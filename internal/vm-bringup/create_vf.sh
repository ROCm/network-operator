PFS=$(lspci -nn -d 1dd8:1002 | awk 'match($1, /[0-9a-z]+/) { print substr( $0, RSTART, RLENGTH )}')

for bus in $PFS; do
        echo 1 > /sys/bus/pci/devices/0000\:$bus\:00.0/sriov_numvfs
done
