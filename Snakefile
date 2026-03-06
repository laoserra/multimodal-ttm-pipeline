shell.executable("/bin/bash")
import os
import yaml

# --------------------------------------------------
# Load configuration
# --------------------------------------------------
with open("config/pipeline.yaml", "r") as f:
    config = yaml.safe_load(f)

MODES = [m.lower() for m in config['pipeline']['ttm']['modes']]
TODS = list(config['pipeline']['ttm']['transit']['departure_times'].keys())

# --------------------------------------------------
# Helper: active TTM validation outputs
# --------------------------------------------------
def get_final_outputs():
    """Build the full list of files we want to exist at the end."""
    outputs = [
        config['pipeline']['network']['osm']['output_file'],
        os.path.join(config['pipeline']['routing']['router_dir'], "network.dat")
    ]

    # Active TTMs
    for mode in MODES:
        path = config['pipeline']['ttm'][mode]['output']['output_dir']
        outputs.append(os.path.join(path, "validation_passed.txt"))

    # Transit TTMs
    for tod in TODS:
        path = config['pipeline']['ttm']['transit']['output']['output_dir']
        outputs.append(os.path.join(path, f"ttm_transit_{tod}_validation_passed.txt"))

    # Add the final CSV summary
    outputs.append("data/processed/ttm/pipeline_summary.csv")

    return outputs

# --------------------------------------------------
# Rule: Final targets
# --------------------------------------------------
rule all:
    input: get_final_outputs()

# --------------------------------------------------
# Step 1: Prepare OSM
# --------------------------------------------------
rule prepare_osm:
    output:
        raw = config['pipeline']['network']['osm']['input_file'],
        filtered = config['pipeline']['network']['osm']['output_file']
    log: "logs/osm/prepare_osm.log"
    shell:
        "bash config/prepare_osm.sh > {log} 2>&1"

# --------------------------------------------------
# Step 2: Resolve latest BODS
# --------------------------------------------------
rule link_latest_bods:
    input:
        parent = config['pipeline']['network']['gtfs']['bods']['output_dir']
    output:
        link = directory("data/processed/timetable/bods_latest")
    shell:
        """
        LATEST=$(ls -td {input.parent}*/ | head -1)
        rm -rf {output.link}
        ln -s "$LATEST" {output.link}
        """

# --------------------------------------------------
# Step 3: Build router
# --------------------------------------------------
rule build_router:
    input:
        osm = config['pipeline']['network']['osm']['output_file'],
        bods = config['pipeline']['routing']['gtfs']['bods_dir'],
        atoc = config['pipeline']['routing']['gtfs']['atoc_dir']
    output:
        dat = os.path.join(config['pipeline']['routing']['router_dir'], "network.dat"),
        meta = os.path.join(config['pipeline']['routing']['router_dir'], "router_version.yaml")
    threads: 99  # Allows wrapper to use all cores if user runs with --cores >1
    log: "logs/router/build.log"
    shell:
        "bash config/run_02_build_router.sh 2> {log}"

# --------------------------------------------------
# Step 4: Compute WALK / BICYCLE
# --------------------------------------------------
rule compute_active_ttm:
    input:
        dat = os.path.join(config['pipeline']['routing']['router_dir'], "network.dat")
    output:
        # Using wildcards {mode} to keep it generic
        batch = "data/processed/ttm/dz_lsoa/{mode}/batch_001.parquet"
    threads: 1
    params:
        mode_upper = lambda wildcards: wildcards.mode.upper()
    log: "logs/ttm/active_{mode}.log"
    shell:
        "bash config/run_03_04_compute_ttm_bike_walk.sh {params.mode_upper} > {log} 2>&1"

# --------------------------------------------------
# Step 5: Transit TTM
# --------------------------------------------------
rule compute_transit_ttm:
    input:
        dat = os.path.join(config['pipeline']['routing']['router_dir'], "network.dat")
    output:
        batch = "data/processed/ttm/dz_lsoa/transit/ttm_transit_{tod}_batch_001.parquet"
    log: "logs/ttm/transit_{tod}.log"
    shell:
        "bash config/run_05_compute_ttm_transit.sh {wildcards.tod} > {log} 2>&1"

# --------------------------------------------------
# Step 6: Validate WALK/BICYCLE
# --------------------------------------------------
rule validate_active:
    input:
        batch = "data/processed/ttm/dz_lsoa/{mode}/batch_001.parquet",
        centroids = config['pipeline']['routing']['pop_weighted_centroids']['file']
    output:
        passed = touch("data/processed/ttm/dz_lsoa/{mode}/validation_passed.txt")
    shell:
        "Rscript R/lib/validate_pipeline_outputs.R $(dirname {input.batch}) {input.centroids}"

# --------------------------------------------------
# Step 7: Validate Transit
# --------------------------------------------------
rule validate_transit:
    input:
        batch = "data/processed/ttm/dz_lsoa/transit/ttm_transit_{tod}_batch_001.parquet",
        centroids = config['pipeline']['routing']['pop_weighted_centroids']['file']
    output:
        passed = touch("data/processed/ttm/dz_lsoa/transit/ttm_transit_{tod}_validation_passed.txt")
    shell:
        "Rscript R/lib/validate_pipeline_outputs.R $(dirname {input.batch}) {input.centroids}"

# --------------------------------------------------
# Step 8: Final Pipeline Summary
# --------------------------------------------------
rule create_pipeline_summary:
    input:
        # This rule waits until ALL validation files exist
        get_final_outputs()[:-1] # All files except the CSV itself
    output:
        csv = "data/processed/ttm/pipeline_summary.csv"
    shell:
        "Rscript R/lib/generate_summary.R {output.csv} {input}"

# --------------------------------------------------
# Utility: Clean outputs
# --------------------------------------------------
rule clean_logs:
    shell: "rm -rf logs/*/*.log"

rule clean_all:
    shell: 
        """
        rm -rf data/processed/ttm/dz_lsoa/*
        rm -f data/processed/ttm/pipeline_summary.csv
        """
