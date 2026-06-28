#!/usr/bin/env bash

set -e
set -u
set -o pipefail

SCRIPTPATH="$( cd "$(dirname "$0")" >/dev/null 2>&1 ; pwd -P )"
FUNCPATH="${SCRIPTPATH}/.lib/functions.sh"
# shellcheck disable=SC1090
. "${FUNCPATH}"

PRUNE="${SCRIPTPATH}/../timemachine-prune"

# Snapshot names in timemachine's format, oldest first.
# Lexical order == chronological order for this format.
SNAP1="2018-01-06__18-43-30"
SNAP2="2018-01-06__18-44-23"
SNAP3="2018-01-06__18-50-44"
SNAP4="2018-01-06__18-50-52"
SNAP5="2018-01-06__18-51-00"

print_section "20 timemachine-prune (local)"


# -------------------------------------------------------------------------------------------------
# HELPERS
# -------------------------------------------------------------------------------------------------

###
### Assert a path exists
###
assert_exists() {
	local path="${1}"
	if [ -e "${path}" ] || [ -L "${path}" ]; then
		printf "[TEST] [OK]   Exists: %s\\r\\n" "${path}"
	else
		printf "[TEST] [FAIL] Expected to exist but is missing: %s\\r\\n" "${path}"
		return 1
	fi
}

###
### Assert a path does NOT exist
###
assert_absent() {
	local path="${1}"
	if [ -e "${path}" ] || [ -L "${path}" ]; then
		printf "[TEST] [FAIL] Expected to be removed but still exists: %s\\r\\n" "${path}"
		return 1
	else
		printf "[TEST] [OK]   Removed: %s\\r\\n" "${path}"
	fi
}

###
### (Re)create a clean backup destination with 5 snapshots, a 'current'
### symlink and some unrelated entries that must never be touched.
###
populate_dest() {
	local dst="${1}"

	run "rm -rf ${dst}"
	run "mkdir -p ${dst}"
	run "mkdir -p ${dst}/${SNAP1} ${dst}/${SNAP2} ${dst}/${SNAP3} ${dst}/${SNAP4} ${dst}/${SNAP5}"
	run "ln -s ${SNAP5} ${dst}/current"
	# Unrelated entries that do not match the snapshot glob.
	run "mkdir -p ${dst}/not-a-snapshot"
	run "touch ${dst}/keepme.txt"
}


### ################################################################################################
### ################################################################################################
###
### Round 1: DRY-RUN must not delete anything
###
### ################################################################################################
### ################################################################################################

print_headline "Dry-run (keep 2) must not delete anything"

DST_DIR="$( create_tmp_dir )"
populate_dest "${DST_DIR}"

print_subline "Run prune in dry-run mode"
run "${PRUNE} -k 2 ${DST_DIR}"

print_subline "Validate all snapshots are still present"
assert_exists "${DST_DIR}/${SNAP1}"
assert_exists "${DST_DIR}/${SNAP2}"
assert_exists "${DST_DIR}/${SNAP3}"
assert_exists "${DST_DIR}/${SNAP4}"
assert_exists "${DST_DIR}/${SNAP5}"
assert_exists "${DST_DIR}/current"
assert_exists "${DST_DIR}/not-a-snapshot"
assert_exists "${DST_DIR}/keepme.txt"


### ################################################################################################
### ################################################################################################
###
### Round 2: FORCE keeps the newest N and removes the rest
###
### ################################################################################################
### ################################################################################################

print_headline "Force (keep 2) removes all but the newest two"

populate_dest "${DST_DIR}"

print_subline "Run prune with --force"
run "${PRUNE} -k 2 -f ${DST_DIR}"

print_subline "Validate the newest two snapshots survived"
assert_exists "${DST_DIR}/${SNAP4}"
assert_exists "${DST_DIR}/${SNAP5}"

print_subline "Validate the older three snapshots were removed"
assert_absent "${DST_DIR}/${SNAP1}"
assert_absent "${DST_DIR}/${SNAP2}"
assert_absent "${DST_DIR}/${SNAP3}"

print_subline "Validate non-snapshot entries were left untouched"
assert_exists "${DST_DIR}/current"
assert_exists "${DST_DIR}/not-a-snapshot"
assert_exists "${DST_DIR}/keepme.txt"


### ################################################################################################
### ################################################################################################
###
### Round 3: keep >= number of snapshots removes nothing
###
### ################################################################################################
### ################################################################################################

print_headline "Force (keep 10) keeps everything when fewer snapshots exist"

populate_dest "${DST_DIR}"

print_subline "Run prune with --force keeping more than present"
run "${PRUNE} -k 10 -f ${DST_DIR}"

print_subline "Validate all snapshots survived"
assert_exists "${DST_DIR}/${SNAP1}"
assert_exists "${DST_DIR}/${SNAP2}"
assert_exists "${DST_DIR}/${SNAP3}"
assert_exists "${DST_DIR}/${SNAP4}"
assert_exists "${DST_DIR}/${SNAP5}"


### ################################################################################################
### ################################################################################################
###
### Round 4: invalid arguments must fail
###
### ################################################################################################
### ################################################################################################

print_headline "Invalid arguments are rejected"

print_subline "Missing -k/--keep must fail"
if run "${PRUNE} ${DST_DIR}" "0"; then
	printf "[TEST] [FAIL] Expected non-zero exit without --keep\\r\\n"
	exit 1
else
	printf "[TEST] [OK]   Refused to run without --keep\\r\\n"
fi

print_subline "Non-numeric --keep must fail"
if run "${PRUNE} -k abc ${DST_DIR}" "0"; then
	printf "[TEST] [FAIL] Expected non-zero exit for non-numeric --keep\\r\\n"
	exit 1
else
	printf "[TEST] [OK]   Refused non-numeric --keep\\r\\n"
fi

print_subline "Missing <dest> must fail"
if run "${PRUNE} -k 2" "0"; then
	printf "[TEST] [FAIL] Expected non-zero exit without <dest>\\r\\n"
	exit 1
else
	printf "[TEST] [OK]   Refused to run without <dest>\\r\\n"
fi
