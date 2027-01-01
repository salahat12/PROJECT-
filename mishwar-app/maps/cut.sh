#!/bin/sh
# Writes /data/area.osm.pbf. Does nothing if it is already there; to update the map, see README.md.
set -e
cd /data
if [ -s area.osm.pbf ]; then echo "area.osm.pbf is ready"; exit 0; fi
if [ ! -s full.osm.pbf ]; then
  echo "Downloading $MAP_URL"
  curl -fL --retry 3 -o full.part "$MAP_URL"
  mv full.part full.osm.pbf
fi
# "smart" and the two types keep whole town and governorate borders, which addresses need.
osmium extract -b "$MAP_AREA" -s smart -S types=multipolygon,boundary --overwrite \
  -f pbf -o area.part full.osm.pbf
mv area.part area.osm.pbf
rm full.osm.pbf
ls -l area.osm.pbf
