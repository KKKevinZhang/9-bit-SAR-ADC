# Reproducing the measurements

[Project](../README.md) · [Board setup](hardware.md) · [Acquisition](acquisition.md) · [Results](results.md)

## Offline verification with Python

From the repository root, run the following in a Python environment with NumPy. Neither MATLAB nor bench access is needed for this path.

```bash
python -m pip install "numpy>=1.26"
python silicon/verify.py
```

[verify.py](verify.py) is an independent numerical check added for this repository. It reads the supplied files without modifying them. It checks the 2 kHz logic excerpt against the archived codes, recomputes the two full FFT records, checks every supported histogram bin and transition, verifies the H2 location in the 21-point summary, and rebuilds all 21 power averages from the underlying 105 paired readings.

| Expected output | Value |
|---|---|
| 2 kHz logic excerpt | 1,024 words matched to the archived codes |
| Low-tone SNDR | 42.38560 dB |
| High-tone SNDR | 41.99099 dB |
| Local histogram | Codes 19–498, 400,018 samples |

The distribution includes three complete decoded records, one short logic trace, the dynamic sweep summaries and the paired power readings.

## Replaying the original MATLAB analysis

In MATLAB, starting at the repository root, use the following commands. The short trace demonstrates the decoder. Use the full code streams for FFT and histogram analysis.

```matlab
cd silicon/bench
selftest_lab3
c = lab3_config(2);
[s,d] = lab3.decode('../data/logic_excerpt.csv',c);
assert(height(s) == 1024)
```

The following uses decoded words and the archived EOC-derived rate. It avoids estimating the sample rate from the rounded clock label.

```matlab
scratch = tempname;
mkdir(scratch)
for name = ["2k","249k","static"]
    files = gunzip(fullfile("..","data",name+"_codes.csv.gz"),scratch);
    x = readtable(files{1});
    r = readtable(fullfile("..","data",name+".csv"));
    if name == "static"
        [curve,m] = lab3.linearity(x.Code,true);
        assert(m.FirstCode == 19 && m.LastCode == 498)
    else
        [m,h] = lab3.spectrum(x.Code,r.Fs_Sps,r.Requested_Hz,10);
        assert(abs(m.SNDR_dB-r.SNDR_dB) < 1e-5)
    end
    disp(m)
end
```

For a complete DSView capture of your own, [replay_capture.m](bench/replay_capture.m) accepts a file, report page, actual input tone and configuration. Review bit order and timing before interpreting the output. The page number selects a measurement recipe.

## Bench acquisition

The [bench package](bench/README.md) contains the project MATLAB entry points and a Python DSLogic acquisition helper. Hardware entry points can enable generator outputs. Review the schematic, termination, rail selection, clock levels, current-monitor configuration and read delay first. [The EVM package](reference-bench/README.md) is separate and expects TI PLABS files.

| Entry point | Archived experiment | Instrument and read offset |
|---|---|---|
| [page2_spectrum_2k](bench/page2_spectrum_2k.m) | 2 kHz single tone | AFG3052C, −40 ns |
| [page3_spectrum_250k](bench/page3_spectrum_250k.m) | 249 kHz single tone | AFG3052C, −40 ns |
| [page4_frequency_sweep](bench/page4_frequency_sweep.m) | 1–100 kHz, 21 points | AFG3022C, −224 ns |
| [page5_power_sweep](bench/page5_power_sweep.m) | 1 kHz–10 MHz nominal clock, 21 points | Keysight 33532A and MSO-X 3104G, grounded monitor reference |
| [page6_linearity](bench/page6_linearity.m) | 997.3 Hz sine histogram | AFG3022C, −224 ns |

[lab3_config.m](bench/lab3_config.m) sets 2 MHz, 30% duty, 250 MS/s analyzer sampling and a 1.2 V analyzer threshold by default. Pages 2 and 3 use 3 Vpp with 0.495 V offset at the generator. The other recipes default to 2.8 Vpp and 0.515 V. These are software settings under the specified load convention. They are not target swings at the ADC pins.

[generator.m](bench/+lab3/generator.m) uses pulse mode for adjustable duty on the supported Tektronix devices and square-wave mode on the Keysight path. It checks waveform, amplitude, frequency, duty and load readbacks. [capture_dslogic.py](bench/capture_dslogic.py) writes time-stamped state changes. The MATLAB flow records settings, decoded words, timing metadata and result tables. The [current-monitor path](bench/page5_current_monitor.m) takes paired scope readings and can run independently of logic capture.

## Data index

| Files | Contents |
|---|---|
| [Pin table](data/pins.csv) | Digital, analog and supply pads in die order |
| [2 kHz](data/2k_codes.csv.gz), [249 kHz](data/249k_codes.csv.gz), [997.3 Hz](data/static_codes.csv.gz) | Full decoded code columns in original sample order, gzip-compressed CSV |
| [2 kHz logic excerpt](data/logic_excerpt.csv) | First 1,024 conversions with the sample-count header adjusted to the excerpt |
| [Tone 1](data/2k.csv), [tone 2](data/249k.csv), [H1–H10 low](data/2k_harmonics.csv), [H1–H10 high](data/249k_harmonics.csv) | Original single-tone results and harmonic locations |
| [1 MS/s low](data/2k_1msps.csv), [1 MS/s high](data/249k_1msps.csv), [sweep](data/sweep.csv) | Secondary clock checks and 21 frequency points |
| [Local run](data/static.csv), [all codes](data/static_linearity.csv) | Coverage, histogram, DNL and lower-transition INL |
| [Power](data/power.csv), [monitor](data/monitor.csv) | Nominal clock, rail values, digital verification flags and paired readings |
| [Source comparison](data/evm_sources.csv), [EVM sweep](data/evm_sweep.csv), [histograms](data/evm_histogram.csv) | Commercial ADS8860 measurements only |

The distribution omits full logic archives, absolute project paths, per-device serial numbers, student IDs, course handouts, native board libraries and private design files. The EVM sweep requires an explicit VISA resource. The two EVM helpers that previously embedded one use the AFG_VISA_RESOURCE environment variable.
