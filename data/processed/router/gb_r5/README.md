# R5 Router Artifacts

This directory contains the compiled **R5 routing network** (`network.dat`) used to compute travel time matrices (TTMs) for Great Britain.

## Management

While this network is generated via the `R/015_build_router.R` script, it is **strongly recommended** to execute the build via Snakemake. The pipeline automatically manages the dependencies between OSM filtering, GTFS conversion, and the specific memory requirements needed for a GB-wide build.
