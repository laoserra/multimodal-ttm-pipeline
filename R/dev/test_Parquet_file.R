library(arrow)
library(dplyr)

# Read the entire file
df <- read_parquet("data/processed/ttm/dz_lsoa/bike/batch_036.parquet")

# View the first few rows
head(df)
