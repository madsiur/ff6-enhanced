#!/usr/bin/env python3

import binascii
import sys
import numpy as np
import romtools as rt


if __name__ == "__main__":
    # open the ROM file
    rom_path = sys.argv[1]
    with open(rom_path, 'rb') as rom_file:
        rom_bytes = bytearray(rom_file.read())

    checksum_offsets = [0xFFDC]  # 0x7FDC for LoROM
    if len(rom_bytes) > 0x400000:
        # ExHiROM: the SNES sees the header at 0x40FFC0
        checksum_offsets.append(0x40FFDC)

    checksum = np.array([0xAAAA, 0x5555], dtype=np.uint16)

    # write a dummy checksum in the SNES headers
    for offset in checksum_offsets:
        rom_bytes[offset:offset+4] = checksum.tobytes()

    # read the ROM data and calculate the SNES checksum
    checksum[1] = rt.mirror_sum(rom_bytes)
    checksum[0] = checksum[1] ^ 0xFFFF
    for offset in checksum_offsets:
        rom_bytes[offset:offset+4] = checksum.tobytes()

    # print the result
    print('SNES Checksum: 0x%04X' % checksum[1])
    print('ROM CRC32: 0x%08X' % (binascii.crc32(rom_bytes) & 0xFFFFFFFF))

    # write the calculated checksum in the SNES header
    with open(rom_path, 'wb') as rom_file:
        rom_file.write(rom_bytes)
