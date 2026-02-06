# Router (R5)

This directory contains the **R5 routing network** (`network.dat`) used to compute travel time matrices (TTMs) for multiple transport modes (bike, walk, bus, rail, etc.).

## Contents

- `network.dat`  
  Prebuilt R5 routing graph generated from OpenStreetMap and GTFS inputs.

- `router_version.yaml`  
  Metadata describing how the router was built:
  - build timestamp (UTC)
  - `r5r` package version
  - checksum of OSM + GTFS inputs (used to prevent unnecessary rebuilds)

## How it is built

The router is created by running:

```bash
Rscript R/02_build_router.R
