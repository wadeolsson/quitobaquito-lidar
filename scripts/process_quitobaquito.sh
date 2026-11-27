#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../pipelines"

echo "==> Extracting point cloud from EPT (AZ_OrganPipeCactusNM_1_2020)..."
pdal pipeline extract.json

echo "==> Generating ground-classified DEM..."
pdal pipeline dem.json

echo "==> Generating hillshade..."
gdaldem hillshade ../data/processed/quitobaquito_dem.tif ../data/processed/quitobaquito_hillshade.tif

echo "Done. Outputs in data/raw and data/processed."
