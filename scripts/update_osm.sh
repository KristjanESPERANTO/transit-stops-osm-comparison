#!/bin/bash
set -e

url="$1"
if [ -z "$url" ]; then 1>&2 echo 'missing 1st argument: url'; exit 1; fi
dest_file="$2"
if [ -z "$dest_file" ]; then 1>&2 echo 'missing 2nd argument: dest_file'; exit 1; fi

if [ -z "$OSMIUM_UPDATE" ]; then 1>&2 echo 'missing env var: OSMIUM_UPDATE'; exit 1; fi

script_dir=$(dirname "$(realpath "$0")")
download_script="$script_dir/download.sh"

if [ ! -f "$dest_file" ]; then
	"$download_script" "$url" "$dest_file"
	exit $?
fi

update_log=$(mktemp "${TMPDIR:-/tmp}/update-osm.XXXXXX")
set +e
$OSMIUM_UPDATE >"$update_log" 2>&1
update_status=$?
set -e

if [ "$update_status" -le 1 ]; then
	rm -f "$update_log"
	exit 0
fi

cat "$update_log" >&2
pbf_is_stale=false
if [ -n "$(find "$dest_file" -mtime +30 -print 2>/dev/null)" ] || grep -Eqi 'cannot download state information|too old|replication.*(404|missing|expired)' "$update_log"; then
	pbf_is_stale=true
fi
rm -f "$update_log"

if [ "$pbf_is_stale" != true ]; then
	echo "Incremental OSM update failed; keeping the existing PBF and retrying later." >&2
	exit 0
fi

full_download="${dest_file}.full-download.$$"
rm -f "$full_download"
trap 'rm -f "$full_download"' EXIT

echo "PBF is stale or its replication state expired; downloading a fresh extract." >&2
if "$download_script" "$url" "$full_download"; then
	mv "$full_download" "$dest_file"
else
	echo "Full OSM download failed; the existing PBF was kept." >&2
	exit 1
fi
