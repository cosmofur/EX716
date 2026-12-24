#!/usr/bin/env python3

"""
bin2bram.py

Convert a raw EX716 binary image into two hexadecimal
memory initialization files for the FPGA BRAM64K module.

Memory organization:

    mem_even[n] = memory[n * 2]
    mem_odd[n]  = memory[n * 2 + 1]

Each output file contains exactly 32768 hexadecimal
byte values, one per line.

The complete memory image represents segment zero
of the EX716 24-bit address space.

No external Python packages are required.
"""

import argparse
import sys
from pathlib import Path


MEMORY_SIZE = 65536
BANK_SIZE = MEMORY_SIZE // 2


def parse_integer(value):
    """
    Accept decimal, hexadecimal, octal or binary values.

    Examples:
        256
        0x0100
        0o400
        0b100000000
    """

    try:
        return int(value, 0)
    except ValueError:
        raise argparse.ArgumentTypeError(
            f"Invalid integer: {value}"
        )


def write_bank(filename, data):
    """
    Write one complete memory bank in the format
    expected by SystemVerilog $readmemh.

    Each line contains one eight-bit hexadecimal value.
    """

    if len(data) != BANK_SIZE:
        raise ValueError(
            f"Incorrect bank size: {len(data)}"
        )

    with filename.open("w", encoding="ascii") as f:
        f.writelines(f"{value:02X}\n" for value in data)


def convert_binary(input_file, output_prefix, origin, fill):
    """
    Construct a complete 64 KiB memory image and
    distribute its bytes between the two BRAM banks.
    """

    if not 0 <= origin < MEMORY_SIZE:
        raise ValueError(
            f"Origin outside segment zero: 0x{origin:X}"
        )

    if not 0 <= fill <= 255:
        raise ValueError(
            f"Fill value outside byte range: {fill}"
        )

    # Read the original binary without interpreting
    # its contents or changing byte order.

    binary = input_file.read_bytes()
    binary_size = len(binary)

    if binary_size == 0:
        raise ValueError("Input binary is empty")

    # Reject images that would extend beyond segment zero.
    # Do not silently truncate or wrap the input.

    end_address = origin + binary_size

    if end_address > MEMORY_SIZE:
        raise ValueError(
            f"Binary exceeds segment boundary: "
            f"origin=0x{origin:04X}, "
            f"size={binary_size}, "
            f"available={MEMORY_SIZE - origin}"
        )

    # Construct the complete logical memory image.
    # All unused locations receive the specified fill byte.

    image = bytearray([fill]) * MEMORY_SIZE

    # Insert the binary at its requested byte address.

    image[origin:end_address] = binary

    # Separate even and odd byte addresses.
    #
    # Python extended slicing:
    #
    #     image[start:stop:step]
    #
    # A step of two selects every second byte.

    even_bank = image[0::2]
    odd_bank = image[1::2]

    # Construct output filenames.

    even_file = Path(f"{output_prefix}_even.hex")
    odd_file = Path(f"{output_prefix}_odd.hex")

    # Create the output directory if necessary.

    even_file.parent.mkdir(parents=True, exist_ok=True)

    write_bank(even_file, even_bank)
    write_bank(odd_file, odd_bank)

    # Population counts provide a convenient diagnostic
    # for checking synthesized BRAM initialization data.

    even_bits = sum(value.bit_count() for value in even_bank)
    odd_bits = sum(value.bit_count() for value in odd_bank)

    print()
    print("========================================")
    print("EX716 BRAM IMAGE CONVERSION")
    print("========================================")
    print(f"Input file       : {input_file}")
    print(f"Input size       : {binary_size} bytes")
    print(f"Origin           : 00:{origin:04X}")
    print(f"Last byte        : 00:{end_address - 1:04X}")
    print(f"Fill byte        : 0x{fill:02X}")
    print(f"Unused memory    : {MEMORY_SIZE - binary_size} bytes")
    print()
    print(f"Even bank        : {even_file}")
    print(f"Even bank size   : {len(even_bank)} bytes")
    print(f"Even set bits    : {even_bits}")
    print()
    print(f"Odd bank         : {odd_file}")
    print(f"Odd bank size    : {len(odd_bank)} bytes")
    print(f"Odd set bits     : {odd_bits}")
    print()
    print(f"Total set bits   : {even_bits + odd_bits}")
    print("========================================")


def main():

    parser = argparse.ArgumentParser(
        description=(
            "Convert an EX716 raw binary into "
            "FPGA BRAM initialization files."
        )
    )

    parser.add_argument(
        "input",
        type=Path,
        help="Input raw binary file"
    )

    parser.add_argument(
        "-o", "--output",
        type=Path,
        default=Path("build/boot"),
        help="Output filename prefix (default: build/boot)"
    )

    parser.add_argument(
        "--origin",
        type=parse_integer,
        default=0,
        help="Starting byte address (default: 0x0000)"
    )

    parser.add_argument(
        "--fill",
        type=parse_integer,
        default=0,
        help="Unused memory fill byte (default: 0x00)"
    )

    args = parser.parse_args()

    try:
        convert_binary(
            args.input,
            args.output,
            args.origin,
            args.fill
        )

    except (OSError, ValueError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())

