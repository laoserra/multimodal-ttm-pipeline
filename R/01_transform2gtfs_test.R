############################################################################
############################################################################
###                                                                      ###
###                  TRANSFORM TRANSIT SCHEDULE TO GTFS                  ###
###                                                                      ###
############################################################################
############################################################################

# DATE: 2023-06-23

# Load packages -----------------------------------------------------------

#remotes::install_github("ITSleeds/UK2GTFS")
library(sf)
library(stringr)
library(gtfstools)


# Re-write Bus Open Data feed ---------------------------------------------

# Read feed
obd_feed <- 'data/timetable/busopendata/raw/bod_2024-03-05_21.00.01_gtfs.zip'
busopendata <- gtfstools::read_gtfs(obd_feed)

# Transform frequencies to stop times
converted_busopendata <- gtfstools::frequencies_to_stop_times(busopendata)

# Out directory
feed_date <- str_extract(obd_feed, "\\d{4}-\\d{2}-\\d{2}")
feed_date <- gsub("-", '', feed_date)
out_bod_dir <- paste0('data/timetable/busopendata/', feed_date, '/')
dir.create(out_bod_dir)
# Out feed
out_bod_feed <- paste0(out_bod_dir, 'bods_', feed_date, '.gtfs.zip')

# Write feed
gtfstools::write_gtfs(
  gtfs = converted_busopendata, 
  path = out_bod_feed
)

# GTFS validator
obd_validator_path <- download_validator(out_bod_dir)

# Validate feed
validate_gtfs(
  gtfs = out_bod_feed, 
  output_path = out_bod_dir,
  validator_path = obd_validator_path, 
  html_preview = FALSE,
  overwrite = TRUE
)


# Clean env.
rm(list = ls())
