systemctl show k3s --property MemoryCurrent --value | numfmt --to=iec-i --suffix=B
