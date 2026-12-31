# Characterizing the fabricated ADC

[Overview](../README.md) · [Hardware](hardware.md) · [Acquisition](acquisition.md) · [Replay](replay.md)

The device under test is Group 3, selected as core 6 on the shared die. The measured transfer includes the stimulus, board, ADC and capture chain. The dynamic tests use a nominal 2 MHz clock. The supply-current experiment changes the clock independently.

## Dynamic performance

| Measurement | Low-frequency tone | Higher-frequency tone |
|---|---:|---:|
| Requested input | 2 kHz | 249 kHz |
| Fitted fundamental | 2,000.018 Hz | 249,002.037 Hz |
| EOC-derived sample rate | 2,000,016.16 S/s | 2,000,016.24 S/s |
| FFT length | 400,018 | 400,018 |
| Signal level | −0.091 dBFS | −0.100 dBFS |
| Code range | 1–509 | 0–508 |
| Endpoint hits | 0 | 87 |
| SNR | 50.55 dB | 50.73 dB |
| SNDR | 42.39 dB | 41.99 dB |
| THD | −43.10 dBc (0.699%) | −42.61 dBc (0.740%) |
| SFDR | 45.49 dBc | 45.10 dBc |
| Largest spur | 3,999.85 Hz | 498,001.63 Hz |
| ENOB | 6.75 bits | 6.68 bits |

The configured high tone is 249 kHz, confirmed by the fitted fundamental. The table rounds the values stored in the run summaries.

![2 kHz waveform and both spectrum views](figures/tone-2k.png)

[Low-tone metrics](data/2k.csv) · [Harmonic levels](data/2k_harmonics.csv)

![249 kHz waveform and both spectrum views](figures/tone-249k.png)

[High-tone metrics](data/249k.csv) · [Harmonic levels](data/249k_harmonics.csv)

### What accounts for the gap between SNR and SNDR?

The two spectra have similar noise-only performance. The harmonic contribution tells a different story. With the fundamental power normalized to one, noise power is 10^(−SNR/10) and resolved distortion power is 10^(THD_dBc/10). The fraction of noise-plus-distortion power attributable to resolved harmonics is about **84.7% at 2 kHz and 86.6% at 249 kHz**.

| Component | 2 kHz input | 249 kHz input |
|---|---:|---:|
| H2 | −45.49 dBc | −45.10 dBc |
| H3 | −51.57 dBc | −50.84 dBc |
| H4 | −54.68 dBc | −53.75 dBc |
| H5 | −51.38 dBc | −50.73 dBc |

The second harmonic sets the measured SFDR at both input frequencies. These are end-to-end measurements of the source, input conditioning, converter and capture chain.

### Choosing 249 kHz and integrating the FFT

At exactly 250 kHz and 2 MS/s, an ideal record repeats every eight samples. H7 folds onto H1 and H8 folds to DC. Moving the input to 249 kHz places those terms near 257 kHz and 8 kHz. H5 folds near 755 kHz. These peaks can be integrated separately. At 2 MS/s, 249 kHz is roughly one quarter of Nyquist.

[The MATLAB implementation](bench/+lab3/spectrum.m) trims to an even record, removes the mean, applies a periodic four-term Blackman–Harris window, and forms a one-sided power spectrum normalized by window energy. Each bin spans about 5 Hz. It interpolates the peak using three log-power samples and integrates the central bin and four bins on each side. A plotted peak bin and an integrated tone power are different quantities.

H2 through H10 are folded into the first Nyquist band. Overlapping harmonic masks contribute once to total distortion. If a harmonic intersects DC or H1, the script withholds SNR and THD. SNDR and SFDR then describe only separable content. This also matters for the [commercial ADC reference run](reference.md).

| Metric | Computation |
|---|---|
| SNR | 10 log₁₀(signal power / residual noise power) after masking harmonic bands |
| SNDR | 10 log₁₀(signal power / all non-DC, non-fundamental power) |
| SFDR | 10 log₁₀(signal power / strongest integrated spur power) |
| THD in percent | 100 × √(resolved harmonic power / signal power) |
| ENOB | (SNDR in dB − 1.76) / 6.02, with no amplitude correction |

### Input-frequency sweep

![Measured SNR, SFDR and SNDR versus input frequency](figures/sweep.png)

The [21 logarithmic points](data/sweep.csv) from 1 to 100 kHz used the AFG3022C, a read offset of −224 ns and a measured fundamental between −0.595 and −0.588 dBFS. The two stand-alone FFT captures used the AFG3052C and −40 ns. Treat these as distinct runs.

| Quantity | Minimum | Maximum |
|---|---:|---:|
| SNR | 50.20 dB | 52.98 dB |
| SNDR | 41.63 dB | 42.02 dB |
| SFDR | 44.23 dBc | 44.81 dBc |

SNDR spans only 0.395 dB. In all 21 records the largest spur falls within one FFT bin of twice the fitted input. The sweep covers 1–100 kHz at the measured input levels shown above.

A separate clock comparison yielded 42.37 dB SNDR at [2 kHz and 1 MS/s](data/2k_1msps.csv) and 41.90 dB at [249 kHz and 1 MS/s](data/249k_1msps.csv). The two sample rates provide a second comparison at the same nominal input frequencies.

## Local linearity

![Local endpoint-fit INL and DNL](figures/linearity.png)

The histogram uses **400,018 conversions at 997.3 Hz input**. The largest sampled phase gap was about 6.25 × 10⁻⁶ cycles. The record spans codes 19 through 498. The endpoints of this observed range are only partially constrained by the sinusoidal drive.

[Linearity extraction](bench/+lab3/linearity.m) accumulates 512 counts, forms the empirical CDF F(k), and estimates the transition into code k+1 as −cos(π F(k)) in normalized units. The endpoint line joins T20 and T498. Its slope is (T498 − T20)/478. DNL uses measured width divided by that local step minus one. INL is the deviation of each transition from this line, divided by the same step.

| Result | Valid domain | Observed range |
|---|---|---|
| DNL | Complete widths of codes 20–497 | −1.00 to +3.06 LSB |
| INL | Transitions into codes 20–498 | −4.21 to +1.23 LSB |

The CSV leaves unsupported values blank or NaN. The two endpoints of the local INL fit are zero by construction. This record cannot qualify full-scale linearity.

[Run summary](data/static.csv) · [All 512 code bins](data/static_linearity.csv)

## Rail power

![Measured supply power versus nominal sampling clock](figures/power.png)

The measurement used a Keysight generator, an external current monitor and a two-channel oscilloscope. In the selected run the **monitor reference was grounded**. This reference is distinct from the ADC input common mode of 0.5 V. Scope CH1 measured the monitor output and CH2 measured the actual DUT rail.

For each pair of readings, I = (Vsense − Vzero) / (10,000 V/A) and P = Vrail × I. The average is taken over **five paired power products**. Multiplying the two averages discards the covariance of rail voltage and current. Over this data set that shortcut changes the result by up to about 0.064 µW.

| Nominal clock | Mean DUT rail | Mean current | Mean 1 V path power |
|---|---:|---:|---:|
| 1 kHz | 0.99724 V | 152.644 µA | 152.24 µW |
| 1 MHz | 0.98230 V | 157.732 µA | 154.95 µW |
| 1.585 MHz | 0.98954 V | 163.586 µA | 161.89 µW |
| 2.512 MHz | 0.98588 V | 166.152 µA | 163.80 µW |
| 10 MHz | 0.96516 V | 184.054 µA | 177.65 µW |

Power ranged from 150.25 to 177.65 µW over 21 clock settings. The curve is fairly flat at low clock rates and rises at the high end. The rail also falls to 0.96516 V at the highest point. Supply variation and measurement scatter limit any attempt to extract switching capacitance from the slope.

The presentation estimated roughly 162 µW around 2 MHz. The grid brackets 2 MHz without sampling it exactly. At that approximate operating point 162 µW / 2 MHz gives about **81 pJ per nominal clock** on the monitored path. This is neither a measured point at exactly 2 MHz nor a full-system efficiency figure. The 2.5 V supply is excluded, and the power sweep used generator readback with digital verification disabled at every point.

[21 power points](data/power.csv) · [105 scope pairs](data/monitor.csv) · [Acquisition code](bench/page5_current_monitor.m)

## Measurement scope

The [post-fill simulation](../README.md#verification-and-simulation) reports 49.93 dB under the Cadence expression `spectrum_snr`. Measured SNDR uses the integrated power of all non-fundamental AC bins as its denominator. For direct comparison, both records would need the same signal, sample rate and spectral masks.

The design report gives a simulated average of 260.7 µW. The measured curve covers the monitored 1 V supply only, with the clock axis taken from the generator. The FFT measurements establish dynamic performance at their separately recorded EOC rates.
