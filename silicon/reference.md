# Validating the measurement method on a commercial ADC

[Project](../README.md) · [Board](hardware.md) · [Custom ADC measurements](results.md) · [EVM scripts](reference-bench/README.md)

Before testing the fabricated chip, we exercised the acquisition and analysis chain on a **16-bit ADS8860** using channel 1 of the TI PLABS-SAR evaluation module. This experiment answers three questions. How can each record be associated with its programmed stimulus? Does the source affect measured distortion? How do filtering and harmonic folding change the interpretation of a sweep?

The EVM used its 5 V reference and sampled at 1 MS/s with 262,144 samples per record. The data below belong to that setup alone.

## Two sources at the same nominal frequency

![Spectra from the TI PSI and Tektronix AFG](figures/evm-page1_spectra.png)

| Source | Input | Reconstructed swing | SNR | SNDR | SFDR |
|---|---:|---:|---:|---:|---:|
| TI PSI | 2.000 kHz | 4.637 Vpp | 92.39 dB | 89.04 dB | 92.72 dBc |
| Tektronix AFG | 2.003 kHz | 4.655 Vpp | 91.25 dB | 83.38 dB | 84.64 dBc |
| Tektronix AFG | 20 kHz | 2.385 Vpp | 85.72 dB | 83.98 dB | 90.80 dBc |

At approximately 2 kHz, switching sources changed SNDR by 5.66 dB despite comparable swing. The noise-only difference was 1.14 dB. The second harmonic was approximately 8 dB stronger relative to the fundamental in the AFG record. This makes source characterization useful before attributing a spur to the device under test.

The AFG delivered 2.385 Vpp at the ADC for the 20 kHz test. The channel 1 response has a low-pass corner around 16 kHz. Recording the reconstructed swing alongside the dynamic metrics allows a frequency sweep to distinguish changes in input level from changes in the measured noise floor. [Source data](data/evm_sources.csv)

## Automated source sweep

Python configured the Tektronix AFG3022C over VISA and SCPI. PLABS ran in continuous mode. After changing frequency the controller checked operation completion and frequency readback, waited 10 seconds, then required a fresh complete PLABS record. It tracked completed frequencies for resumption and saved the files for MATLAB analysis.

![EVM frequency sweep and reconstructed input level](figures/evm-Page5_SNR_SNDR_ADC_input.png)

![EVM spur-free dynamic range](figures/evm-Page6_SFDR.png)

The [37-point data set](data/evm_sweep.csv) runs from 100 Hz to 250 kHz at a nominal source setting of 4.9 Vpp with 2.5 V offset. The reconstructed input falls from approximately 4.95 Vpp to 0.30 Vpp. A declining signal-to-noise ratio under these conditions includes the loss of signal power at the ADC pins. A bandwidth test at constant ADC input would require amplitude correction and another sweep.

At 250 kHz with 1 MS/s sampling, the third harmonic aliases to the fundamental. The [249 kHz control point](data/evm_sweep.csv) separates those frequencies. The reference analysis uses a Kaiser window with β = 18 and an eight-bin half-width. The custom-chip software uses a different window and explicitly checks for overlaps.

## Histogram convergence and the fit convention

Each source contributed 49 records, giving **12,845,056 samples per source**. The sine histogram gives a cumulative probability estimate at each transition. We removed gain and offset with a best-fit line over the tested region.

![Two-source code density analysis](figures/evm-page3_linearity.png)

| Source | Codes tested | Maximum absolute DNL | Maximum absolute INL | Empty tested codes |
|---|---:|---:|---:|---:|
| PSI | 2,397–63,163 | 0.242 LSB | 1.734 LSB | 0 |
| AFG | 2,381–63,387 | 0.337 LSB | 2.782 LSB | 0 |

[Histogram comparison](data/evm_histogram.csv) · [EVM linearity implementation](reference-bench/shared_matlab/lab2_linearity.m)

A sine histogram assumes a particular input probability density. Source distortion can bias the reconstructed thresholds, even with millions of samples. The fabricated ADC uses an endpoint fit over its own observed range. Different resolution, drive and fit conventions preclude a direct comparison of the two INL tables.

## What carried over to silicon

The custom platform retained per-point metadata, generator readback, checks on the observed fundamental and explicit harmonic folding. It replaced the PLABS cache with simultaneous data, EOC and clock capture. The [acquisition software](acquisition.md) associates every parallel word with its conversion marker before passing the sequence to the same classes of spectral and histogram measurements.
