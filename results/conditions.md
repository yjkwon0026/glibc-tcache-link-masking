# glibc 2.39 allocation and deallocation times

The `default` setting uses the standard allocator configuration. The `fastbin` setting disables tcache. The `mixed` workload includes requests outside the fastbin size range. An arena limit of 0 uses the default limit. A limit of 1 makes all threads share one arena.

Each detailed row shows the median percentage change in elapsed time across paired blocks and its 95% percentile bootstrap confidence interval (CI). Positive values mean the first build took longer than the second. **Bold medians** exceed 6% before rounding. Each comparison has its own confidence interval.

| Arena limit | Setting | Comparison | Medians ≤ 6% | Medians ≤ 5% | Maximum | 95% upper limits ≤ 6% | 95% upper limits ≤ 5% | CIs entirely above zero |
|---|---|---|---:|---:|---:|---:|---:|---:|
| 0 | default | reset/base | 40/40 | 38/40 | +5.731% | 38/40 | 36/40 | 38/40 |
| 0 | default | combined/base | 38/40 | 34/40 | +6.084% | 34/40 | 27/40 | 40/40 |
| 0 | default | combined/reset | 40/40 | 40/40 | +4.236% | 40/40 | 39/40 | 26/40 |
| 0 | fastbin | reset/base | 40/40 | 40/40 | +2.876% | 40/40 | 40/40 | 21/40 |
| 0 | fastbin | combined/base | 40/40 | 36/40 | +5.735% | 39/40 | 35/40 | 32/40 |
| 0 | fastbin | combined/reset | 40/40 | 40/40 | +3.836% | 40/40 | 40/40 | 32/40 |
| 0 | Overall | reset/base | 80/80 | 78/80 | +5.731% | 78/80 | 76/80 | 59/80 |
| 0 | Overall | combined/base | 78/80 | 70/80 | +6.084% | 73/80 | 62/80 | 72/80 |
| 0 | Overall | combined/reset | 80/80 | 80/80 | +4.236% | 80/80 | 79/80 | 58/80 |

## reset / base

| Arena limit | Setting | Round | Caller offset (B) | Workload | Threads | Median [95% CI] |
|---|---|---:|---:|---|---:|---:|
| 0 | default | 1 | 0 | one | 1 | +4.042 [+3.402, +4.286] |
| 0 | default | 1 | 0 | one | 4 | +1.500 [+1.324, +1.761] |
| 0 | default | 1 | 0 | resident | 1 | +4.367 [+3.884, +4.824] |
| 0 | default | 1 | 0 | resident | 4 | +2.447 [+2.133, +2.760] |
| 0 | default | 1 | 0 | burst | 1 | +0.092 [-0.307, +1.075] |
| 0 | default | 1 | 0 | burst | 4 | +3.109 [+1.783, +3.800] |
| 0 | default | 1 | 0 | mixed | 1 | +1.138 [+0.873, +1.564] |
| 0 | default | 1 | 0 | mixed | 4 | +1.465 [+1.092, +1.880] |
| 0 | default | 1 | 0 | overflow | 1 | +2.638 [+2.043, +3.414] |
| 0 | default | 1 | 0 | overflow | 4 | +0.871 [+0.726, +0.967] |
| 0 | default | 1 | 16 | one | 1 | +4.065 [+3.695, +4.337] |
| 0 | default | 1 | 16 | one | 4 | +1.691 [+1.256, +2.358] |
| 0 | default | 1 | 16 | resident | 1 | +4.401 [+3.651, +5.059] |
| 0 | default | 1 | 16 | resident | 4 | +2.707 [+2.144, +2.967] |
| 0 | default | 1 | 16 | burst | 1 | +3.886 [+3.322, +4.752] |
| 0 | default | 1 | 16 | burst | 4 | +5.654 [+2.885, +6.245] |
| 0 | default | 1 | 16 | mixed | 1 | +1.832 [+1.452, +2.055] |
| 0 | default | 1 | 16 | mixed | 4 | +1.989 [+1.808, +2.311] |
| 0 | default | 1 | 16 | overflow | 1 | +4.172 [+3.831, +4.275] |
| 0 | default | 1 | 16 | overflow | 4 | +0.689 [+0.559, +0.858] |
| 0 | fastbin | 1 | 0 | one | 1 | -1.267 [-1.470, -1.024] |
| 0 | fastbin | 1 | 0 | one | 4 | -0.415 [-0.505, -0.220] |
| 0 | fastbin | 1 | 0 | resident | 1 | +1.402 [+1.078, +1.681] |
| 0 | fastbin | 1 | 0 | resident | 4 | -0.150 [-0.190, -0.047] |
| 0 | fastbin | 1 | 0 | burst | 1 | +2.099 [+0.416, +3.758] |
| 0 | fastbin | 1 | 0 | burst | 4 | +0.113 [+0.028, +0.191] |
| 0 | fastbin | 1 | 0 | mixed | 1 | +2.876 [+2.702, +3.310] |
| 0 | fastbin | 1 | 0 | mixed | 4 | +0.971 [+0.813, +1.034] |
| 0 | fastbin | 1 | 0 | overflow | 1 | -0.507 [-1.167, +0.465] |
| 0 | fastbin | 1 | 0 | overflow | 4 | +0.017 [-0.055, +0.125] |
| 0 | fastbin | 1 | 16 | one | 1 | +0.447 [+0.249, +0.603] |
| 0 | fastbin | 1 | 16 | one | 4 | -0.523 [-0.870, -0.335] |
| 0 | fastbin | 1 | 16 | resident | 1 | +2.072 [+1.819, +2.346] |
| 0 | fastbin | 1 | 16 | resident | 4 | -0.143 [-0.195, -0.028] |
| 0 | fastbin | 1 | 16 | burst | 1 | +2.282 [+1.020, +3.256] |
| 0 | fastbin | 1 | 16 | burst | 4 | +0.172 [+0.063, +0.184] |
| 0 | fastbin | 1 | 16 | mixed | 1 | +2.160 [+2.000, +2.665] |
| 0 | fastbin | 1 | 16 | mixed | 4 | +1.019 [+0.957, +1.084] |
| 0 | fastbin | 1 | 16 | overflow | 1 | -0.841 [-1.457, -0.276] |
| 0 | fastbin | 1 | 16 | overflow | 4 | +0.057 [-0.045, +0.088] |
| 0 | default | 2 | 0 | one | 1 | +4.072 [+3.592, +4.422] |
| 0 | default | 2 | 0 | one | 4 | +1.755 [+1.399, +2.098] |
| 0 | default | 2 | 0 | resident | 1 | +4.344 [+4.137, +4.732] |
| 0 | default | 2 | 0 | resident | 4 | +3.084 [+2.684, +3.239] |
| 0 | default | 2 | 0 | burst | 1 | +0.098 [-0.790, +1.347] |
| 0 | default | 2 | 0 | burst | 4 | +3.191 [+2.339, +4.467] |
| 0 | default | 2 | 0 | mixed | 1 | +1.860 [+1.639, +2.379] |
| 0 | default | 2 | 0 | mixed | 4 | +1.253 [+0.787, +2.047] |
| 0 | default | 2 | 0 | overflow | 1 | +2.860 [+2.429, +3.229] |
| 0 | default | 2 | 0 | overflow | 4 | +0.718 [+0.406, +0.952] |
| 0 | default | 2 | 16 | one | 1 | +4.182 [+3.439, +4.693] |
| 0 | default | 2 | 16 | one | 4 | +2.640 [+1.562, +3.198] |
| 0 | default | 2 | 16 | resident | 1 | +4.830 [+4.302, +4.936] |
| 0 | default | 2 | 16 | resident | 4 | +2.847 [+1.813, +4.349] |
| 0 | default | 2 | 16 | burst | 1 | +4.562 [+3.588, +5.149] |
| 0 | default | 2 | 16 | burst | 4 | +5.731 [+3.785, +8.190] |
| 0 | default | 2 | 16 | mixed | 1 | +1.963 [+1.568, +2.534] |
| 0 | default | 2 | 16 | mixed | 4 | +1.957 [+1.596, +2.629] |
| 0 | default | 2 | 16 | overflow | 1 | +3.822 [+3.542, +4.546] |
| 0 | default | 2 | 16 | overflow | 4 | +0.643 [+0.247, +1.027] |
| 0 | fastbin | 2 | 0 | one | 1 | -1.437 [-1.649, -1.205] |
| 0 | fastbin | 2 | 0 | one | 4 | -0.616 [-1.138, -0.422] |
| 0 | fastbin | 2 | 0 | resident | 1 | +1.619 [+1.009, +2.194] |
| 0 | fastbin | 2 | 0 | resident | 4 | -0.146 [-0.350, -0.032] |
| 0 | fastbin | 2 | 0 | burst | 1 | +1.686 [+0.300, +2.199] |
| 0 | fastbin | 2 | 0 | burst | 4 | +0.079 [-0.058, +0.168] |
| 0 | fastbin | 2 | 0 | mixed | 1 | +2.756 [+2.617, +3.320] |
| 0 | fastbin | 2 | 0 | mixed | 4 | +1.011 [+0.854, +1.153] |
| 0 | fastbin | 2 | 0 | overflow | 1 | -0.582 [-0.922, +0.128] |
| 0 | fastbin | 2 | 0 | overflow | 4 | +0.008 [-0.133, +0.126] |
| 0 | fastbin | 2 | 16 | one | 1 | +0.527 [+0.366, +1.684] |
| 0 | fastbin | 2 | 16 | one | 4 | -0.433 [-0.493, -0.381] |
| 0 | fastbin | 2 | 16 | resident | 1 | +1.965 [+1.817, +2.197] |
| 0 | fastbin | 2 | 16 | resident | 4 | -0.154 [-0.237, -0.054] |
| 0 | fastbin | 2 | 16 | burst | 1 | +2.091 [+1.146, +3.079] |
| 0 | fastbin | 2 | 16 | burst | 4 | +0.103 [+0.038, +0.126] |
| 0 | fastbin | 2 | 16 | mixed | 1 | +2.230 [+1.763, +2.457] |
| 0 | fastbin | 2 | 16 | mixed | 4 | +1.038 [+0.962, +1.119] |
| 0 | fastbin | 2 | 16 | overflow | 1 | -0.533 [-1.036, +0.044] |
| 0 | fastbin | 2 | 16 | overflow | 4 | -0.032 [-0.099, +0.000] |

## combined / base

| Arena limit | Setting | Round | Caller offset (B) | Workload | Threads | Median [95% CI] |
|---|---|---:|---:|---|---:|---:|
| 0 | default | 1 | 0 | one | 1 | +4.248 [+4.048, +4.756] |
| 0 | default | 1 | 0 | one | 4 | +1.804 [+1.568, +2.182] |
| 0 | default | 1 | 0 | resident | 1 | +5.117 [+4.425, +5.526] |
| 0 | default | 1 | 0 | resident | 4 | +2.678 [+2.445, +3.126] |
| 0 | default | 1 | 0 | burst | 1 | +4.776 [+3.516, +5.865] |
| 0 | default | 1 | 0 | burst | 4 | +4.853 [+4.032, +6.462] |
| 0 | default | 1 | 0 | mixed | 1 | +2.317 [+1.796, +2.895] |
| 0 | default | 1 | 0 | mixed | 4 | +1.598 [+1.356, +1.914] |
| 0 | default | 1 | 0 | overflow | 1 | +3.686 [+3.080, +4.454] |
| 0 | default | 1 | 0 | overflow | 4 | +1.662 [+1.545, +1.947] |
| 0 | default | 1 | 16 | one | 1 | +4.493 [+4.175, +5.407] |
| 0 | default | 1 | 16 | one | 4 | +1.956 [+1.520, +2.467] |
| 0 | default | 1 | 16 | resident | 1 | +4.947 [+3.892, +5.325] |
| 0 | default | 1 | 16 | resident | 4 | +2.951 [+2.516, +3.430] |
| 0 | default | 1 | 16 | burst | 1 | +4.162 [+3.499, +4.760] |
| 0 | default | 1 | 16 | burst | 4 | **+6.037** [+5.091, +6.338] |
| 0 | default | 1 | 16 | mixed | 1 | +2.786 [+2.557, +3.070] |
| 0 | default | 1 | 16 | mixed | 4 | +2.564 [+1.973, +2.693] |
| 0 | default | 1 | 16 | overflow | 1 | **+6.084** [+5.679, +6.689] |
| 0 | default | 1 | 16 | overflow | 4 | +1.726 [+1.522, +1.884] |
| 0 | fastbin | 1 | 0 | one | 1 | +2.256 [+1.914, +2.355] |
| 0 | fastbin | 1 | 0 | one | 4 | -0.652 [-0.747, -0.524] |
| 0 | fastbin | 1 | 0 | resident | 1 | +4.158 [+3.851, +4.462] |
| 0 | fastbin | 1 | 0 | resident | 4 | +1.499 [+1.396, +1.672] |
| 0 | fastbin | 1 | 0 | burst | 1 | -5.281 [-6.602, -3.845] |
| 0 | fastbin | 1 | 0 | burst | 4 | +0.884 [+0.810, +0.914] |
| 0 | fastbin | 1 | 0 | mixed | 1 | +5.735 [+5.475, +6.149] |
| 0 | fastbin | 1 | 0 | mixed | 4 | +2.127 [+2.038, +2.235] |
| 0 | fastbin | 1 | 0 | overflow | 1 | +3.235 [+2.488, +3.937] |
| 0 | fastbin | 1 | 0 | overflow | 4 | +1.381 [+1.291, +1.469] |
| 0 | fastbin | 1 | 16 | one | 1 | +2.915 [+2.602, +3.101] |
| 0 | fastbin | 1 | 16 | one | 4 | -0.686 [-1.420, -0.612] |
| 0 | fastbin | 1 | 16 | resident | 1 | +4.579 [+4.397, +4.885] |
| 0 | fastbin | 1 | 16 | resident | 4 | +1.451 [+1.361, +1.508] |
| 0 | fastbin | 1 | 16 | burst | 1 | -3.488 [-5.133, -2.178] |
| 0 | fastbin | 1 | 16 | burst | 4 | +0.842 [+0.615, +0.939] |
| 0 | fastbin | 1 | 16 | mixed | 1 | +5.296 [+5.069, +5.560] |
| 0 | fastbin | 1 | 16 | mixed | 4 | +2.083 [+2.029, +2.179] |
| 0 | fastbin | 1 | 16 | overflow | 1 | +1.292 [+0.669, +2.607] |
| 0 | fastbin | 1 | 16 | overflow | 4 | +1.440 [+1.330, +1.467] |
| 0 | default | 2 | 0 | one | 1 | +4.413 [+4.297, +4.679] |
| 0 | default | 2 | 0 | one | 4 | +1.991 [+1.558, +2.393] |
| 0 | default | 2 | 0 | resident | 1 | +4.909 [+4.459, +5.111] |
| 0 | default | 2 | 0 | resident | 4 | +3.471 [+2.644, +4.026] |
| 0 | default | 2 | 0 | burst | 1 | +3.698 [+3.239, +4.438] |
| 0 | default | 2 | 0 | burst | 4 | +4.939 [+3.827, +7.016] |
| 0 | default | 2 | 0 | mixed | 1 | +2.437 [+2.177, +2.772] |
| 0 | default | 2 | 0 | mixed | 4 | +1.080 [+0.577, +1.463] |
| 0 | default | 2 | 0 | overflow | 1 | +4.202 [+3.154, +4.710] |
| 0 | default | 2 | 0 | overflow | 4 | +1.678 [+1.466, +1.830] |
| 0 | default | 2 | 16 | one | 1 | +3.942 [+3.321, +4.473] |
| 0 | default | 2 | 16 | one | 4 | +2.185 [+1.682, +3.124] |
| 0 | default | 2 | 16 | resident | 1 | +4.760 [+4.193, +5.045] |
| 0 | default | 2 | 16 | resident | 4 | +3.070 [+2.035, +3.889] |
| 0 | default | 2 | 16 | burst | 1 | +5.149 [+3.968, +5.655] |
| 0 | default | 2 | 16 | burst | 4 | +5.975 [+5.362, +8.755] |
| 0 | default | 2 | 16 | mixed | 1 | +2.486 [+1.903, +2.992] |
| 0 | default | 2 | 16 | mixed | 4 | +2.542 [+1.949, +3.526] |
| 0 | default | 2 | 16 | overflow | 1 | +5.891 [+5.617, +6.502] |
| 0 | default | 2 | 16 | overflow | 4 | +1.620 [+1.219, +1.846] |
| 0 | fastbin | 2 | 0 | one | 1 | +2.040 [+1.872, +2.320] |
| 0 | fastbin | 2 | 0 | one | 4 | -0.584 [-0.730, -0.354] |
| 0 | fastbin | 2 | 0 | resident | 1 | +3.892 [+3.616, +4.482] |
| 0 | fastbin | 2 | 0 | resident | 4 | +1.397 [+1.064, +1.558] |
| 0 | fastbin | 2 | 0 | burst | 1 | -5.327 [-7.239, -4.157] |
| 0 | fastbin | 2 | 0 | burst | 4 | +0.885 [+0.474, +1.071] |
| 0 | fastbin | 2 | 0 | mixed | 1 | +5.197 [+4.947, +5.625] |
| 0 | fastbin | 2 | 0 | mixed | 4 | +2.121 [+1.796, +2.247] |
| 0 | fastbin | 2 | 0 | overflow | 1 | +2.247 [+1.252, +3.121] |
| 0 | fastbin | 2 | 0 | overflow | 4 | +1.440 [+1.369, +1.663] |
| 0 | fastbin | 2 | 16 | one | 1 | +2.675 [+2.526, +3.130] |
| 0 | fastbin | 2 | 16 | one | 4 | -0.650 [-0.717, -0.575] |
| 0 | fastbin | 2 | 16 | resident | 1 | +4.745 [+4.533, +5.218] |
| 0 | fastbin | 2 | 16 | resident | 4 | +1.494 [+1.345, +1.593] |
| 0 | fastbin | 2 | 16 | burst | 1 | -4.657 [-5.834, -4.136] |
| 0 | fastbin | 2 | 16 | burst | 4 | +0.914 [+0.813, +1.374] |
| 0 | fastbin | 2 | 16 | mixed | 1 | +5.040 [+4.774, +5.323] |
| 0 | fastbin | 2 | 16 | mixed | 4 | +2.065 [+2.016, +2.134] |
| 0 | fastbin | 2 | 16 | overflow | 1 | +1.981 [+1.134, +2.765] |
| 0 | fastbin | 2 | 16 | overflow | 4 | +1.407 [+1.276, +1.455] |

## combined / reset

| Arena limit | Setting | Round | Caller offset (B) | Workload | Threads | Median [95% CI] |
|---|---|---:|---:|---|---:|---:|
| 0 | default | 1 | 0 | one | 1 | +0.267 [-0.110, +0.653] |
| 0 | default | 1 | 0 | one | 4 | +0.233 [+0.120, +0.357] |
| 0 | default | 1 | 0 | resident | 1 | +0.327 [+0.062, +0.967] |
| 0 | default | 1 | 0 | resident | 4 | +0.246 [+0.126, +0.463] |
| 0 | default | 1 | 0 | burst | 1 | +4.236 [+2.118, +5.197] |
| 0 | default | 1 | 0 | burst | 4 | +1.610 [+0.831, +2.941] |
| 0 | default | 1 | 0 | mixed | 1 | +1.236 [+0.887, +1.422] |
| 0 | default | 1 | 0 | mixed | 4 | +0.075 [-0.349, +0.280] |
| 0 | default | 1 | 0 | overflow | 1 | +0.862 [+0.245, +1.805] |
| 0 | default | 1 | 0 | overflow | 4 | +0.984 [+0.705, +2.078] |
| 0 | default | 1 | 16 | one | 1 | +0.380 [+0.095, +1.202] |
| 0 | default | 1 | 16 | one | 4 | +0.182 [+0.005, +0.601] |
| 0 | default | 1 | 16 | resident | 1 | +0.164 [-0.251, +0.609] |
| 0 | default | 1 | 16 | resident | 4 | +0.310 [+0.219, +0.438] |
| 0 | default | 1 | 16 | burst | 1 | +0.280 [-0.155, +0.503] |
| 0 | default | 1 | 16 | burst | 4 | -0.086 [-0.498, +0.259] |
| 0 | default | 1 | 16 | mixed | 1 | +0.937 [+0.657, +1.448] |
| 0 | default | 1 | 16 | mixed | 4 | +0.286 [+0.172, +0.545] |
| 0 | default | 1 | 16 | overflow | 1 | +2.006 [+1.800, +3.425] |
| 0 | default | 1 | 16 | overflow | 4 | +0.895 [+0.801, +1.207] |
| 0 | fastbin | 1 | 0 | one | 1 | +3.371 [+3.047, +3.679] |
| 0 | fastbin | 1 | 0 | one | 4 | -0.237 [-0.552, -0.074] |
| 0 | fastbin | 1 | 0 | resident | 1 | +2.559 [+2.412, +2.745] |
| 0 | fastbin | 1 | 0 | resident | 4 | +1.699 [+1.565, +1.800] |
| 0 | fastbin | 1 | 0 | burst | 1 | -7.168 [-8.311, -5.904] |
| 0 | fastbin | 1 | 0 | burst | 4 | +0.792 [+0.745, +0.866] |
| 0 | fastbin | 1 | 0 | mixed | 1 | +2.248 [+1.747, +3.192] |
| 0 | fastbin | 1 | 0 | mixed | 4 | +1.166 [+1.074, +1.306] |
| 0 | fastbin | 1 | 0 | overflow | 1 | +3.836 [+2.809, +4.543] |
| 0 | fastbin | 1 | 0 | overflow | 4 | +1.442 [+1.291, +1.477] |
| 0 | fastbin | 1 | 16 | one | 1 | +2.334 [+1.940, +2.583] |
| 0 | fastbin | 1 | 16 | one | 4 | -0.239 [-0.507, -0.165] |
| 0 | fastbin | 1 | 16 | resident | 1 | +2.504 [+2.155, +2.619] |
| 0 | fastbin | 1 | 16 | resident | 4 | +1.556 [+1.461, +1.670] |
| 0 | fastbin | 1 | 16 | burst | 1 | -5.380 [-7.209, -4.219] |
| 0 | fastbin | 1 | 16 | burst | 4 | +0.757 [+0.594, +0.823] |
| 0 | fastbin | 1 | 16 | mixed | 1 | +2.865 [+2.452, +3.107] |
| 0 | fastbin | 1 | 16 | mixed | 4 | +1.058 [+1.012, +1.140] |
| 0 | fastbin | 1 | 16 | overflow | 1 | +2.840 [+1.566, +3.477] |
| 0 | fastbin | 1 | 16 | overflow | 4 | +1.382 [+1.232, +1.433] |
| 0 | default | 2 | 0 | one | 1 | +0.362 [+0.139, +0.630] |
| 0 | default | 2 | 0 | one | 4 | +0.230 [-0.115, +0.467] |
| 0 | default | 2 | 0 | resident | 1 | +0.623 [+0.229, +0.690] |
| 0 | default | 2 | 0 | resident | 4 | +0.454 [-0.077, +0.617] |
| 0 | default | 2 | 0 | burst | 1 | +3.446 [+2.468, +4.063] |
| 0 | default | 2 | 0 | burst | 4 | +1.733 [+0.322, +3.215] |
| 0 | default | 2 | 0 | mixed | 1 | +0.699 [+0.311, +0.923] |
| 0 | default | 2 | 0 | mixed | 4 | -0.039 [-0.518, +0.209] |
| 0 | default | 2 | 0 | overflow | 1 | +1.406 [+1.083, +1.931] |
| 0 | default | 2 | 0 | overflow | 4 | +0.858 [+0.598, +1.129] |
| 0 | default | 2 | 16 | one | 1 | +0.028 [-0.289, +0.301] |
| 0 | default | 2 | 16 | one | 4 | -0.157 [-1.290, +0.640] |
| 0 | default | 2 | 16 | resident | 1 | -0.033 [-0.641, +0.175] |
| 0 | default | 2 | 16 | resident | 4 | +0.258 [-1.839, +1.792] |
| 0 | default | 2 | 16 | burst | 1 | +0.367 [+0.158, +0.561] |
| 0 | default | 2 | 16 | burst | 4 | +0.048 [-0.302, +2.580] |
| 0 | default | 2 | 16 | mixed | 1 | +0.605 [+0.065, +1.100] |
| 0 | default | 2 | 16 | mixed | 4 | +1.060 [-0.187, +1.387] |
| 0 | default | 2 | 16 | overflow | 1 | +1.776 [+1.383, +2.836] |
| 0 | default | 2 | 16 | overflow | 4 | +0.964 [+0.706, +1.106] |
| 0 | fastbin | 2 | 0 | one | 1 | +3.644 [+3.406, +3.917] |
| 0 | fastbin | 2 | 0 | one | 4 | -0.060 [-0.208, +0.259] |
| 0 | fastbin | 2 | 0 | resident | 1 | +2.329 [+1.905, +2.760] |
| 0 | fastbin | 2 | 0 | resident | 4 | +1.628 [+1.407, +1.877] |
| 0 | fastbin | 2 | 0 | burst | 1 | -7.305 [-8.691, -5.231] |
| 0 | fastbin | 2 | 0 | burst | 4 | +0.721 [+0.552, +0.871] |
| 0 | fastbin | 2 | 0 | mixed | 1 | +2.102 [+1.626, +2.549] |
| 0 | fastbin | 2 | 0 | mixed | 4 | +1.068 [+0.979, +1.186] |
| 0 | fastbin | 2 | 0 | overflow | 1 | +2.564 [+1.980, +2.906] |
| 0 | fastbin | 2 | 0 | overflow | 4 | +1.414 [+1.301, +1.470] |
| 0 | fastbin | 2 | 16 | one | 1 | +2.211 [+1.754, +2.512] |
| 0 | fastbin | 2 | 16 | one | 4 | -0.155 [-0.258, -0.143] |
| 0 | fastbin | 2 | 16 | resident | 1 | +2.570 [+2.329, +2.844] |
| 0 | fastbin | 2 | 16 | resident | 4 | +1.601 [+1.548, +1.694] |
| 0 | fastbin | 2 | 16 | burst | 1 | -6.840 [-7.983, -6.360] |
| 0 | fastbin | 2 | 16 | burst | 4 | +0.812 [+0.705, +0.952] |
| 0 | fastbin | 2 | 16 | mixed | 1 | +3.303 [+2.446, +3.733] |
| 0 | fastbin | 2 | 16 | mixed | 4 | +1.055 [+1.017, +1.124] |
| 0 | fastbin | 2 | 16 | overflow | 1 | +2.483 [+2.041, +3.080] |
| 0 | fastbin | 2 | 16 | overflow | 4 | +1.428 [+1.372, +1.482] |
