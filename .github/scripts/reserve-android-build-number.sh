#!/usr/bin/env bash
set -Eeuo pipefail

# A normal push is the atomic reservation: a concurrent main update forces a retry.
# Never force-push this counter. All Android publication workflows must share it.
readonly counter_file="release-build-number.txt"
readonly max_version_code=2100000000
readonly source_commit="${GITHUB_SHA:?GITHUB_SHA is required}"
readonly output_file="${GITHUB_OUTPUT:?GITHUB_OUTPUT is required}"
readonly run_id="${GITHUB_RUN_ID:?GITHUB_RUN_ID is required}"
readonly run_attempt="${GITHUB_RUN_ATTEMPT:?GITHUB_RUN_ATTEMPT is required}"

number() {
    if [[ ! "$1" =~ ^[0-9]+$ ]] || (( ${#1} > 10 )); then
        echo "Invalid Android build number." >&2
        return 1
    fi
    printf '%s\n' "$((10#$1))"
}
preset_number() {
    local value highest=0 seen=0
    # Production and test presets may coexist. Never reuse any known code.
    while IFS= read -r value; do
        value="$(number "$value")" || return 1
        if (( value > highest )); then highest="$value"; fi
        seen=1
    done < <(sed -n 's/^version\/code=\([0-9][0-9]*\)[[:space:]]*$/\1/p')
    if (( ! seen )); then echo "Missing Android version/code." >&2; return 1; fi
    number "$highest"
}

source_number="$(git show "$source_commit:export_presets.cfg" | preset_number)"
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

reserved_number=""
for attempt in 1 2 3 4 5; do
    git fetch origin main
    git checkout -B release-counter origin/main
    current_number="$(number "$(tr -d '[:space:]' < "$counter_file")")"
    main_number="$(preset_number < export_presets.cfg)"
    floor="$current_number"
    if (( source_number > floor )); then floor="$source_number"; fi
    if (( main_number > floor )); then floor="$main_number"; fi
    if (( floor >= max_version_code )); then
        echo "Android versionCode limit reached." >&2
        exit 1
    fi
    reserved_number=$((floor + 1))
    printf '%s\n' "$reserved_number" > "$counter_file"
    git add -- "$counter_file"
    git commit -m "chore(release): reserve Android build $reserved_number (run $run_id attempt $run_attempt) [skip ci]"
    if git push origin HEAD:refs/heads/main; then break; fi
    reserved_number=""
    echo "main changed during reservation; retrying ($attempt/5)." >&2
done

if [[ -z "$reserved_number" ]]; then
    echo "Unable to reserve an Android build number after five attempts." >&2
    exit 1
fi

# Build the original triggering commit, not the counter commit just pushed.
git checkout --detach "$source_commit"
printf 'build_number=%s\n' "$reserved_number" >> "$output_file"
echo "Reserved Android build number $reserved_number."
