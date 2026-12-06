# Release comparison on iPhone 18 Pro Max (simulator)

iOS-27-0. Xcode 27.1, Build version 27A9275. Each implementation completed one excluded warmup and five measured rounds for each workload.

Latency and sampled memory use the median of five round values. Counts use the sum over five rounds. The kernel high-water mark uses the maximum for the independent workload process. The flag threshold is strictly above +10%. A change from zero to a positive count is flagged with an undefined percentage.

| Workload | Metric | Original | Extracted | Change | Pairs over 10% | Result |
|---|---|---:|---:|---:|---:|---|
| tabs | update_p95_us | 673.541 | 1055.542 | +56.7% | 5/5 | flag |
| tabs | process_peak_MiB | 15.518 | 17.299 | +11.5% | one process per arm | flag |
| tabs | sampled_peak_MiB | 15.440 | 17.237 | +11.6% | 5/5 | flag |
| tabs | display_gaps | 6.000 | 8.000 | +33.3% | 2/5 | proxy flag |
| tabs | CA_hitches | — | — | — | — | unavailable |
| slide | update_p95_us | 325.959 | 319.250 | -2.1% | 1/5 | within gate |
| slide | process_peak_MiB | 13.065 | 12.721 | -2.6% | one process per arm | within gate |
| slide | sampled_peak_MiB | 12.971 | 12.690 | -2.2% | 0/5 | within gate |
| slide | display_gaps | 19.000 | 5.000 | -73.7% | 1/5 | proxy |
| slide | CA_hitches | — | — | — | — | unavailable |
| stepper | update_p95_us | 361.875 | 135.625 | -62.5% | 0/5 | within gate |
| stepper | process_peak_MiB | 13.549 | 13.080 | -3.5% | one process per arm | within gate |
| stepper | sampled_peak_MiB | 13.518 | 12.955 | -4.2% | 0/5 | within gate |
| stepper | display_gaps | 0.000 | 19.000 | from zero | 4/5 | proxy flag |
| stepper | CA_hitches | — | — | — | — | unavailable |
| toggle | update_p95_us | 918.125 | 1483.875 | +61.6% | 5/5 | flag |
| toggle | process_peak_MiB | 12.924 | 13.455 | +4.1% | one process per arm | within gate |
| toggle | sampled_peak_MiB | 12.846 | 13.362 | +4.0% | 0/5 | within gate |
| toggle | display_gaps | 4.000 | 37.000 | +825.0% | 5/5 | proxy flag |
| toggle | CA_hitches | — | — | — | — | unavailable |
| zoom | present_p95_us | 24208.000 | 41320.083 | +70.7% | 3/5 | flag |
| zoom | replace_p95_us | 855.500 | 1665.375 | +94.7% | 2/5 | flag |
| zoom | zoomIn_p95_us | 3797.750 | 5022.167 | +32.2% | 4/5 | flag |
| zoom | zoomOut_p95_us | 475.500 | 484.542 | +1.9% | 1/5 | within gate |
| zoom | dismiss_p95_us | 3248.875 | 5984.125 | +84.2% | 3/5 | flag |
| zoom | process_peak_MiB | 151.612 | 151.940 | +0.2% | one process per arm | within gate |
| zoom | sampled_peak_MiB | 105.596 | 106.159 | +0.5% | 0/5 | within gate |
| zoom | display_gaps | 74.000 | 81.000 | +9.5% | 3/5 | proxy |
| zoom | CA_hitches | — | — | — | — | unavailable |

Flagged metrics include tabs update_p95_us, tabs process_peak_MiB, tabs sampled_peak_MiB, tabs display_gaps (display-link proxy), stepper display_gaps (display-link proxy), toggle update_p95_us, toggle display_gaps (display-link proxy), zoom present_p95_us, zoom replace_p95_us, zoom zoomIn_p95_us, zoom dismiss_p95_us.

Animation Hitches profiler status — xctrace reported: Hitches is not supported on this platform.

Display-link gaps are callback scheduling observations. Process peak includes startup, fixture preparation, the warmup, and all measured rounds in that scenario. Sampled peak is the highest physical footprint sampled during the measured window. Per-frame samples can miss shorter memory peaks.
