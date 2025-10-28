#!/usr/bin/env bash

# Use all CPU cores to speed up compilation
export MAKEFLAGS="-j$(nproc)"

# Install only the packages needed for 00_add_pop_ttwa.R
Rscript -e "renv::install(c('sf','tidyverse','yaml'))"
