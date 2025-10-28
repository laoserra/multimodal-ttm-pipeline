# R/00_add_pop_ttwa.R

# Includes total population to 2011 TTWA geometries 

# Packages
library(yaml)
library(sf)
library(tidyverse)

# Read configuration
config <- yaml::read_yaml("config.yml")

# Read data ---------------------------------------------------------------


# TTWA geoms
ttwa <- st_read(config$paths$input$ttwa_shapefile)
# Read LSOA centroids
centroids <- st_read(config$paths$input$centroids_gpkg)
# Read Population
population_gb <- read_csv(config$paths$input$population_csv)


# Join population to TTWA -------------------------------------------------

# Col names to lowercase
ttwa <- ttwa %>% 
  rename_with(tolower, everything())

# Join population figures to centroids
centroids <- left_join(
  centroids,
  population_gb,
  by = setNames(config$columns$join_centroids, config$columns$join_population)
)

# Spatially join TTWA to centroids
centroids <- st_join(centroids, ttwa)

# Summarise population at TTWA
pop_ttwa <- centroids %>% 
  as.data.frame() %>% 
  group_by(ttwa11cd) %>% 
  summarise(total_population = sum(total_population))

# Join population to TTWA
ttwa <- ttwa %>% 
  left_join(pop_ttwa, by = 'ttwa11cd')

# Save ttwa including population
st_write(
  ttwa,
  config$paths$output_gpkg,
  delete_dsn = config$settings$overwrite_output
)
