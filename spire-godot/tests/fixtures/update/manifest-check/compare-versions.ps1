#Requires -Version 7.0
# Test harness for tests/update_cases.gd::release_version_order_matches_client: runs the real
# tools/update-manifest-check.ps1::Compare-SpireVersion on each pair and prints `<pair index>=<order>`.
# The index, not the pair text, names the pair: console output re-encodes non-ASCII text, while the
# pairs themselves arrive intact as UTF-16 arguments. It orders nothing itself.
param(
    [Parameter(Mandatory)][string]$Check,
    # Pairs separated by ';', the two versions of a pair by '|'.
    [Parameter(Mandatory)][string]$Pairs
)
$ErrorActionPreference = 'Stop'
. $Check
$index = 0
foreach ($pair in $Pairs.Split(';')) {
    $sides = $pair.Split('|')
    Write-Output ([string]$index + '=' + (Compare-SpireVersion $sides[0] $sides[1]))
    $index++
}
