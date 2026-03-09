shell.executable("/bin/bash")
import os
import yaml

# --------------------------------------------------
# Load configuration
# --------------------------------------------------
with open("config/pipeline.yaml", "r") as f:
    config = yaml.safe_load(f)

# --- Ensure directory structure exists on startup ---
os.makedirs(config['pipeline']['network']['gtfs']['atoc']['output_dir'], exist_ok=True)
os.makedirs(config['pipeline']['network']['gtfs']['bods']['output_dir'], exist_ok=True)
os.makedirs("data/processed/timetable", exist_ok=True)

MODES = [m.lower() for m in config['pipeline']['ttm']['modes']]
TODS = list(config['pipeline']['ttm']['transit']['departure_times'].keys())

# --- NEW: Automatically find raw files to process ---
# This looks into your data/raw folders for any .zip files
RAW_BODS_FILES, = glob_wildcards("data/raw/timetable/busopendata/{file}.zip")
RAW_ATOC_FILES, = glob_wildcards("data/raw/timetable/atoc/{file}.zip")

# --------------------------------------------------
# Helper: final outputs
# --------------------------------------------------
def get_final_outputs():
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

    outputs.append("data/processed/ttm/pipeline_summary.csv")
    return outputs

# --------------------------------------------------
# Rule: Final targets
# --------------------------------------------------
rule all:
    input: get_final_outputs()

# --------------------------------------------------
# Step 0: GTFS Conversion
# --------------------------------------------------

rule convert_atoc_to_gtfs:
    input:
        zip = "data/raw/timetable/atoc/{file}.zip"
    output:
        # We expect a .gtfs.zip in the processed folder
        # Note: R script defines the output path internally via config
        gtfs = os.path.join(config['pipeline']['network']['gtfs']['atoc']['output_dir'], "{file}.gtfs.zip")
    log: "logs/gtfs/atoc_{file}.log"
    shell:
        "Rscript R/011_atoc_to_gtfs.R {input.zip} > {log} 2>&1"

rule convert_bods_to_gtfs:
    input:
        zip = "data/raw/timetable/busopendata/{file}.zip"
    output:
        # BODS script creates a timestamped run_id folder.
        # To make Snakemake happy, we touch a 'done' flag in the parent dir
        # because we can't predict the timestamped folder name exactly.
        flag = os.path.join(config['pipeline']['network']['gtfs']['bods']['output_dir'], "{file}.done")
    log: "logs/gtfs/bods_{file}.log"
    shell:
        "Rscript R/012_bods_to_gtfs.R {input.zip} > {log} 2>&1 && touch {output.flag}"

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
        flags = expand(os.path.join(config['pipeline']['network']['gtfs']['bods']['output_dir'], "{file}.done"), file=RAW_BODS_FILES),
        parent = config['pipeline']['network']['gtfs']['bods']['output_dir']
    output:
        # Wrap back in directory()
        link = directory("data/processed/timetable/bods_latest")
    shell:
        """
        # 1. Find the latest folder
        LATEST=$(ls -td {input.parent}/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T*/ | head -1)

        if [ -z "$LATEST" ]; then
            echo "❌ Error: No timestamped BODS folders found."
            exit 1
        fi

        # 2. Force remove any existing file/link
        rm -rf {output.link}

        # 3. Create a RELATIVE symlink
        ln -snfr "$LATEST" {output.link}

        echo "✅ Link created: $(ls -ld {output.link})"
        """

# --------------------------------------------------
# Step 3: Build router
# --------------------------------------------------
rule build_router:
    input:
        osm = config['pipeline']['network']['osm']['output_file'],
        bods = "data/processed/timetable/bods_latest",
        atoc = expand(os.path.join(config['pipeline']['network']['gtfs']['atoc']['output_dir'], "{file}.gtfs.zip"), file=RAW_ATOC_FILES)
    output:
        dat = os.path.join(config['pipeline']['routing']['router_dir'], "network.dat"),
        meta = os.path.join(config['pipeline']['routing']['router_dir'], "router_version.yaml")
    threads: 99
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
