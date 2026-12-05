#Requires -Version 7.0
# Test harness for tests/update_cases.gd::release_version_order_matches_client: runs the real
# tools/update-manifest-check.ps1::Compare-SpireVersion on each pair and prints `<left>|<right>=<order>`.
# It orders nothing itself.
param(
    [Parameter(Mandatory)][string]$Check,
    # Pairs separated by ';', the two versions of a pair by '|'.
    [Parameter(Mandatory)][string]$Pairs
)
$ErrorActionPreference = 'Stop'
. $Check
foreach ($pair in $Pairs.Split(';')) {
    $sides = $pair.Split('|')
    Write-Output ($pair + '=' + (Compare-SpireVersion $sides[0] $sides[1]))
}
