# Travel time matrices Great Britain

This project works on top of the [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) project.

**Context:**
The [ttm_greatbritain](https://github.com/urbanbigdatacentre/ttm_greatbritain) project estimates all-to-all travel time matrices for Great Britain for various modes of transport covering the year of 2023. This estimation was performed by running each individual R script, in a sequence mode, until the last dependent script produces the desired all-to-all travel time matrices for the year 2023. 

**Project aim:**
The aim of this project is to optimize the procedure described above, by creating a data pipeline which automatically orchestrates the whole process, making it possible to easily produce ttms for any year.
