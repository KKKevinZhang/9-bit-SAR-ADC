"""Capture DSLogic U3Pro16 D0-D10 and write a compressed Lab 3 waveform CSV."""

import argparse
from importlib.metadata import version
import math
from pathlib import Path
import sys
import tempfile

import numpy as np


ADC_CHANNEL_COUNT = 11
BUFFER_MODE = 0
# U3Pro16 buffer length is block-aligned.
SAMPLE_ALIGNMENT = 1024


def find_device(ctx, device_index):
    devices = ctx.list_devices()
    matches = [
        index for index, item in enumerate(devices)
        if "u3pro16" in str(item.name).lower()
    ]
    if device_index is None:
        if len(matches) != 1:
            listed = ", ".join(f"{i}: {x.name}" for i, x in enumerate(devices)) or "none"
            raise RuntimeError(
                f"Expected one U3Pro16; found {len(matches)} (devices: {listed}). "
                "Close DSView and use a USB 3 port. Use --device-index if several are attached."
            )
        device_index = matches[0]
    if device_index not in matches:
        raise RuntimeError(f"Device index {device_index} is not a DSLogic U3Pro16.")
    return ctx.get_device(device_index)


def configure(device, ds, requested_rate, threshold, seconds):
    device.set_config(ds.Config.OPERATION_MODE, BUFFER_MODE)
    mode = int(device.get_config(ds.Config.OPERATION_MODE))
    if mode != BUFFER_MODE:
        raise RuntimeError(f"Could not enter buffer mode; device reported mode {mode}.")

    # Keep the full 16-channel buffer profile and export just the wired channels.
    if len(device.channels) != 16:
        raise RuntimeError(
            f"Expected the 16-channel buffer profile; got {len(device.channels)} channels."
        )
    for channel in range(16):
        device.enable_channel(channel, True)

    device.set_config(ds.Config.VTH, float(threshold))
    actual_threshold = float(device.get_config(ds.Config.VTH))
    if not math.isfinite(actual_threshold) or abs(actual_threshold - threshold) > 0.1000001:
        raise RuntimeError(f"Requested threshold {threshold:g} V; device reported {actual_threshold:g} V.")
    device.samplerate = requested_rate
    actual_rate = int(device.samplerate)
    if actual_rate != requested_rate:
        raise RuntimeError(f"Requested {requested_rate} Hz; device reported {actual_rate} Hz.")

    # Request one spare block to accommodate capture alignment.
    minimum_count = max(2, math.ceil(seconds * actual_rate))
    count = ((minimum_count + SAMPLE_ALIGNMENT - 1) // SAMPLE_ALIGNMENT + 1) * SAMPLE_ALIGNMENT
    device.sample_count = count
    actual_count = int(device.sample_count)
    if actual_count < minimum_count:
        raise RuntimeError(f"Only {actual_count:,} samples configured, need at least {minimum_count:,}.")
    print(f"Buffer mode; {actual_rate:,} Sa/s; threshold readback {actual_threshold:g} V; "
          f"configured {actual_count:,} samples (minimum {minimum_count:,}).", flush=True)
    return actual_rate, minimum_count, actual_count


def capture_words(result, minimum_count, configured_count):
    first = np.asarray(result.channel_data(0))
    count = first.size
    if first.ndim != 1 or count < minimum_count:
        raise RuntimeError(f"D0: received {count:,} samples, expected at least {minimum_count:,}.")
    if count < configured_count - SAMPLE_ALIGNMENT:
        raise RuntimeError(f"Capture truncated: received {count:,} of {configured_count:,} configured samples.")
    if count != configured_count:
        print(f"Configured {configured_count:,}; received {count:,} actual samples. "
              "Using actual capture length.", flush=True)
    words = np.zeros(count, dtype=np.uint16)
    for bit in range(ADC_CHANNEL_COUNT):
        states = first if bit == 0 else np.asarray(result.channel_data(bit))
        if states.ndim != 1 or states.size != count:
            raise RuntimeError(
                f"D{bit}: received {states.size:,} samples, expected {count:,} to match D0."
            )
        if states.dtype != np.dtype(bool) and not np.all((states == 0) | (states == 1)):
            raise RuntimeError(f"D{bit}: expected binary logic levels.")
        words |= states.astype(np.uint16) << bit
    return words


def write_csv(path, words, rate):
    """Keep the first and last samples, plus each change on any exported channel."""
    if path.exists():
        raise FileExistsError(f"Choose a new output file: {path}")
    if words.size < 2:
        raise RuntimeError("A waveform CSV requires at least two samples.")

    path.parent.mkdir(parents=True, exist_ok=True)
    suffix = ".csv.tmp"
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="ascii", newline="", prefix=path.stem + ".",
        suffix=suffix, dir=path.parent, delete=False
    ) as handle:
        temp_path = Path(handle.name)
        try:
            handle.write("; Lab 3 DSLogic U3Pro16 capture\n")
            handle.write(f"; Sample rate: {rate} Hz\n")
            handle.write(f"; Sample count: {words.size}\n")
            handle.write("Time(s)," + ",".join(f"D{i}" for i in range(ADC_CHANNEL_COUNT)) + "\n")
            shifts = np.arange(ADC_CHANNEL_COUNT, dtype=np.uint16)
            row_count = 0
            chunk = 250_000
            for start in range(0, words.size, chunk):
                end = min(start + chunk, words.size)
                levels = words[start:end]
                keep = np.empty(levels.size, dtype=bool)
                keep[0] = start == 0 or words[start - 1] != levels[0]
                keep[1:] = levels[1:] != levels[:-1]
                if end == words.size:
                    keep[-1] = True
                ticks = start + np.flatnonzero(keep)
                if not ticks.size:
                    continue
                matrix = np.empty((ticks.size, ADC_CHANNEL_COUNT + 1))
                matrix[:, 0] = ticks / rate
                matrix[:, 1:] = (words[ticks, None] >> shifts) & 1
                np.savetxt(handle, matrix, fmt=["%.16g"] + ["%d"] * ADC_CHANNEL_COUNT, delimiter=",")
                row_count += ticks.size
            handle.close()
            if sys.platform == "win32":
                temp_path.rename(path)
            else:
                # Publish complete content atomically without replacing an older capture.
                import os
                os.link(temp_path, path)
        finally:
            handle.close()
            temp_path.unlink(missing_ok=True)
    return row_count


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--list", action="store_true", help="enumerate devices only")
    action.add_argument("--check", action="store_true", help="verify configuration without acquiring")
    parser.add_argument("--device-index", type=int)
    parser.add_argument("--rate", type=int, default=250_000_000, help="logic rate in samples/s")
    parser.add_argument("--threshold", type=float, default=1.2, help="digital threshold in V")
    parser.add_argument("--seconds", type=float, default=0.020)
    parser.add_argument("--timeout", type=float, default=60)
    parser.add_argument("--output", type=Path, help="destination capture.csv")
    args = parser.parse_args()

    if not args.list:
        if args.rate <= 0 or not 0 <= args.threshold <= 5:
            parser.error("use a positive sample rate and a threshold in 0 to 5 V")
        if not all(math.isfinite(x) and x > 0 for x in (args.seconds, args.timeout)):
            parser.error("capture duration and timeout must be positive and finite")
    if not args.list and not args.check:
        if args.output is None:
            parser.error("a capture requires --output")
        if args.output.exists():
            parser.error(f"choose a new output file: {args.output}")

    import pydsview as ds

    print(f"pydsview {version('pydsview')}", flush=True)
    with ds.DSContext() as ctx:
        if args.list:
            for index, device in enumerate(ctx.list_devices()):
                print(index, device.name, flush=True)
            return
        device = find_device(ctx, args.device_index)
        print(f"Device: {device.name}", flush=True)
        rate, minimum_count, configured_count = configure(device, ds, args.rate, args.threshold, args.seconds)
        if args.check:
            return
        result = device.capture(timeout=args.timeout)
        words = capture_words(result, minimum_count, configured_count)

    rows = write_csv(args.output, words, rate)
    transitions = np.bitwise_or.reduce(words[1:] ^ words[:-1])
    print(f"Saved {rows:,} state rows from {words.size:,} samples to {args.output}", flush=True)
    flat = [f"D{i}" for i in (9, 10) if not int(transitions) & (1 << i)]
    if flat:
        print("No transitions on " + ", ".join(flat) +
              "; check EOC/CLK wiring, threshold and generator state.", flush=True)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"DSLogic: {type(error).__name__}: {error}", file=sys.stderr, flush=True)
        raise SystemExit(1)
