#!/usr/bin/env bash
# Copyright (c) 2018-2022, NVIDIA CORPORATION. All rights reserved.

GPU_DIRECT_RDMA_ENABLED="${GPU_DIRECT_RDMA_ENABLED:-false}"

_mellanox_devices_present() {
    devices_found=0
    for dev in /sys/bus/pci/devices/*; do
        read vendor < $dev/vendor
        if [ "$vendor" = "0x15b3" ]; then
            echo "Mellanox device found at $(basename $dev)"
            return 0
        fi
    done
    echo "No Mellanox devices were found..."
    return 1
}

_gpu_direct_rdma_enabled() {
    if [ "${GPU_DIRECT_RDMA_ENABLED}" = "true" ]; then
        # check if mellanox cards are present
        if  _mellanox_devices_present; then
            return 0
        fi
    fi
    return 1
}
# ---------------------------------------------------------------------------
# GPU auto-detection: choose between the open and the proprietary kernel
# modules based on the GPU that is actually installed on the host.
#
# Background: Blackwell and newer NVIDIA GPUs are only supported by the open
# kernel modules; the proprietary modules fail to initialize them
# (RmInitAdapter failed / "requires use of the NVIDIA open kernel modules").
# Older GPUs (Maxwell up to Hopper/Ada) work with the proprietary modules,
# which stay the default so that existing, already-working nodes are not
# disturbed and no driver rebuild is triggered for them.
#
# The device-ID list is taken from NVIDIA's supportedchips tables and the
# open-gpu-kernel-modules project. EXTEND IT when new GPU architectures are
# released (every new architecture is open-modules-only).
# ---------------------------------------------------------------------------
_NVIDIA_PCI_VENDOR="0x10de"

OPEN_REQUIRED_DEVICE_IDS=(
    # Blackwell datacenter (GB100 / GB200, sm_100)
    "0x2901"  # B200
    "0x2909"  # B200 HGX / HGX B200 168GB
    "0x2920"  # B100
    "0x29bc"  # B100
    "0x2941"  # GB200
    # Blackwell Ultra (GB110 / GB112 / GB120, sm_103)
    "0x3182"  # B300 SXM6
    "0x31a1"  # GB300 Max-Q
    "0x31c2"  # GB300
    "0x31c3"  # GB300
    # Blackwell Spark (GB10, sm_121)
    "0x2e12"  # GB10 / DGX Spark
    # Blackwell client / workstation (GB202 - GB207, sm_120)
    "0x2b85"  # GeForce RTX 5090
    "0x2b87"  # GeForce RTX 5090 D
    "0x2b8c"  # GeForce RTX 5090 D v2
    "0x2bb1"  # RTX PRO 6000 Blackwell Workstation Edition
    "0x2bb2"  # RTX PRO 6000D Blackwell Workstation Edition
    "0x2bb3"  # RTX PRO 5000 / RTX PRO 5000 72GB Blackwell
    "0x2bb4"  # RTX PRO 6000 Blackwell Max-Q Workstation Edition
    "0x2bb5"  # RTX PRO 6000 Blackwell Server Edition
    "0x2bb9"  # RTX 6000D
    "0x2bbd"  # RTX PRO 5500 Blackwell Workstation Edition
    "0x2c02"  # GeForce RTX 5080
    "0x2c05"  # GeForce RTX 5070 Ti
    "0x2c09"  # GeForce RTX 5070
    "0x2c31"  # RTX PRO 4500 Blackwell
    "0x2c33"  # RTX PRO 4000 Blackwell SFF Edition
    "0x2d04"  # GeForce RTX 5060 Ti
    "0x2d05"  # GeForce RTX 5060
    # Rubin (next generation, GR100)
    "0x3041"  # Vera Rubin NVL72
)

# Returns 0 (true) when at least one installed NVIDIA GPU requires the open
# kernel modules (Blackwell or newer); returns 1 otherwise.
_nvidia_gpu_requires_open_modules() {
    local pci_dir="${PCI_DEVICES_DIR:-/sys/bus/pci/devices}"
    local dev vendor device id req
    if [ ! -d "$pci_dir" ]; then
        echo "GPU auto-detect: ${pci_dir} not available; keeping proprietary modules"
        return 1
    fi
    for dev in "$pci_dir"/*; do
        [ -e "$dev/vendor" ] || continue
        vendor=$(cat "$dev/vendor" 2>/dev/null) || continue
        [ "$vendor" = "$_NVIDIA_PCI_VENDOR" ] || continue
        device=$(cat "$dev/device" 2>/dev/null) || continue
        id=$(printf '%s' "$device" | tr 'A-F' 'a-f')
        echo "GPU auto-detect: found NVIDIA GPU ${id} at $(basename "$dev")"
        for req in "${OPEN_REQUIRED_DEVICE_IDS[@]}"; do
            if [ "$id" = "$req" ]; then
                echo "GPU auto-detect: ${id} requires open kernel modules -> kernel-open"
                return 0
            fi
        done
    done
    echo "GPU auto-detect: no open-modules-only GPU found -> proprietary"
    return 1
}
