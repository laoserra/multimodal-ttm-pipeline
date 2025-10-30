#!/usr/bin/env bash


set -e  # stop on error

#for script in R/0*.R; do
#    echo "Running $script..."
#    Rscript "$script"
#done

Rscript "00_add_pop_ttwa.R"

echo "All scripts completed successfully."

