#!/usr/bin/env bash

set -euo pipefail

Rscript R/05_compute_ttm_transit.R "$@"
