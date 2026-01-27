# Travel time matrices Great Britain

This project works on top of the [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) project.

**Context:**
The [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) project estimates all-to-all travel time matrices for Great Britain for various modes of transport covering the year of 2023. This estimation was performed by running each individual R script, in a sequence mode, until the last dependent script produces the desired all-to-all travel time matrices for the year 2023. 

**Project aim:**
The aim of this project is to optimize the procedure described above, by creating a data pipeline which automatically orchestrates the whole process, making it possible to easily produce ttms for any year.

## External Tools

### GTFS Validator

This project uses the official **MobilityData GTFS Validator** to perform structural and semantic validation of generated GTFS feeds.

#### Version and Mode

* **Validator version:** 6.0.0
* **Execution mode:** Offline

The validator JAR is treated as an external, pinned dependency and is **not downloaded automatically** by the pipeline. This ensures:

* Reproducible validation results across runs
* No unexpected changes due to upstream validator updates
* No network dependency during pipeline execution

#### Configuration

The validator is configured via `config/pipeline.yaml`, for example:

```yaml
pipeline:
  tools:
    gtfs_validator:
      version: "6.0.0"
      tools_file: "tools/gtfs-validator-6.0.0.jar"
      mode: "offline"
```

The pipeline will fail fast with a clear error message if the configured JAR file is not found.

#### Output Artefacts

For each GTFS feed, the validator produces the following artefacts:

* `report.html`
* `report.json`
* `system_errors.json`
* `validation_stderr.txt`

These files are automatically moved into a dedicated `validation/` subdirectory under the corresponding run directory to keep outputs organised.

#### Notes

* Newer validator versions are **not checked automatically** when running in offline mode.
* Upgrading the validator version should be a deliberate action and may change validation outcomes.
* If validation rules or severity levels change between versions, historical results may no longer be directly comparable.

For more information, see the [MobilityData GTFS Validator documentation](https://github.com/MobilityData/gtfs-validator).

