# pupfish — Quitobaquito Springs LiDAR

LiDAR acquisition and terrain processing for Quitobaquito Springs, Organ
Pipe Cactus National Monument, AZ — habitat of the endangered Quitobaquito
pupfish (*Cyprinodon eremus*).

![Hillshade derived from USGS 3DEP LiDAR: a bedrock range, its alluvial fans, and braided washes draining east across the basin](docs/hero-hillshade.jpg)

*1 m hillshade built from the raw point cloud by the pipeline below.*

**Why terrain:** *Cyprinodon eremus* survives in a single spring-fed pond and
its outflow. Whether that spring keeps running is a question about how water
moves across and under the surface around it — which is a terrain question
before it is a biology one. This repository is the terrain half: pulling public
LiDAR for the site and turning it into DEMs and hillshades that can actually be
analysed.

## Data source

USGS 3DEP LiDAR, distributed as Entwine Point Cloud (EPT) tiles in the
public, **no-requester-pays** AWS Open Data bucket `usgs-lidar-public`.
Registry: https://registry.opendata.aws/usgs-lidar/

The matching dataset for this area is **`AZ_OrganPipeCactusNM_1_2020`**:

```
EPT root: https://s3-us-west-2.amazonaws.com/usgs-lidar-public/AZ_OrganPipeCactusNM_1_2020/ept.json
Native SRS: EPSG:3857 (Web Mercator)
Points: ~22.8 billion (full dataset)
```

### Finding the right dataset for a new area

Each EPT collection's name + bounding box + point count is listed in:

```
https://raw.githubusercontent.com/hobu/usgs-lidar/master/boundaries/resources.geojson
```

Download it and grep/intersect by name or bbox to find which collection(s)
cover a given AOI. (This is how `AZ_OrganPipeCactusNM_1_2020` was found —
matched on name, confirmed by bbox overlap.)

### AOI used for this run (EPSG:4326)

```
minX=-113.21759565859708  minY=31.885162240246046
maxX=-112.98768511166965  maxY=31.962880913163445
```

(~21km × 8.6km, sourced from an OpenTopography dataset link covering the
full `AZ_OrganPipeCactusNM_1_2020` extent.)

## Tools (installed via Homebrew)

```
brew install pdal gdal awscli
brew install --cask qgis@ltr   # QGIS Long Term Release, for viewing
```

`awscli` isn't actually required for reading — the bucket is public and
PDAL's `readers.ept` reads over plain HTTPS with no credentials.

## Pipeline

```
pipelines/extract.json   readers.ept -> filters.reprojection (EPSG:32612) -> writers.las
pipelines/dem.json       ground-classification filter -> writers.gdal (1m DEM)
scripts/process_quitobaquito.sh   runs both, then gdaldem hillshade
```

Run it:

```
./scripts/process_quitobaquito.sh
```

Outputs:

```
data/raw/quitobaquito_points.laz        clipped, reprojected point cloud (EPSG:32612)
data/processed/quitobaquito_dem.tif     1m ground DEM (GeoTIFF)
data/processed/quitobaquito_hillshade.tif
```

### Key `readers.ept` tuning (see `pipelines/extract.json`)

| option              | value | why |
|---------------------|-------|-----|
| `resolution`         | `2.0` | Caps which octree depth gets fetched. Without this, PDAL tries to pull full-resolution data for the whole bbox (hundreds of millions of points) and S3 reads start failing/timing out. |
| `requests`           | `4`   | Number of concurrent worker threads fetching tiles. Default is 15 — too aggressive, caused random tile read failures under this network. |
| `ignore_unreadable`  | `true`| Skip any single flaky tile instead of aborting the whole pipeline. |

If you hit `Could not read from '...laz'` errors, it's almost always one of
the above — lower `resolution`, lower `requests`, or both.

## Viewing the data

**QGIS (recommended)** — drag the `.tif` files and the `.laz` file straight
into the canvas. QGIS 3.x has native point cloud layer support (style by
classification/elevation). For a relief-shaded terrain view: put the
hillshade layer above the DEM, set its blend mode to **Multiply**, and
style the DEM with a singleband pseudocolor terrain ramp underneath.

**Google Earth Pro** — not a good fit for this data. No point cloud
support at all, and it expects EPSG:4326; the rasters here are in UTM 12N
(EPSG:32612) for correct distance/area math during processing. Reproject
first if you really want a quick globe-context look:

```
gdalwarp -t_srs EPSG:4326 data/processed/quitobaquito_hillshade.tif data/processed/quitobaquito_hillshade_wgs84.tif
```

**CloudCompare** — best option if you mainly want to explore the point
cloud in 3D.

## Gotcha: large downloads can stall silently

Both the EPT tile fetches and the QGIS cask `.dmg` download hit this: a
multi-hundred-MB/GB single-connection transfer can drop to 0 bytes/sec and
just hang — no error, no timeout, sometimes for hours. Homebrew's and
curl's defaults don't catch this.

Detection: sample the file size twice, a few seconds apart. If it hasn't
grown, it's stalled.

Recovery:

```
curl -C - --speed-limit 1000 --speed-time 20 --retry 5 --retry-delay 5 \
  -o <path> <url>
```

`--speed-limit`/`--speed-time` aborts (and lets `--retry` retry) if
throughput stays below 1000 B/s for 20 consecutive seconds, instead of
hanging forever. For a stalled Homebrew cask download specifically: resume
directly into `~/Library/Caches/Homebrew/downloads/<hash>--<name>` with the
command above, strip the `.incomplete` suffix once it finishes, then rerun
`brew install --cask <name>` — Homebrew will find the now-complete cached
file and skip straight to installing.
