#Requires -Version 7.0
# docs/spec/update-check.md「发布侧脚本」: the one read-back check of update manifest bytes. Both
# release scripts dot-source this file and call Assert-UpdateManifest; no second copy of these
# checks may exist anywhere else:
#  - tools/update-manifest.ps1 runs it on its temporary file, before -Out appears;
#  - tools/sign-update-manifest.ps1 runs it on -Manifest before anything is signed, so a manifest
#    edited by hand after generation (say, notes grown past the limit) is refused instead of being
#    signed and then silently rejected by every client (update/update_manifest.gd::evaluate).
# Checked, in this order: 1..65536 bytes (the client's MAX_BYTES), no UTF-8 BOM, no CR, strict
# UTF-8, strict JSON, latest.version in the release grammar (Test-SpireReleaseVersion), at least one platform, every platform's full.url and full.mirror start
# with https://, and every patches[] entry of every platform is one the client can accept: from and
# to non-empty strings, from in the release grammar, to == latest.version, to strictly newer than from (Compare-SpireVersion), url and mirror https://, bytes a whole number in
# (0, 256 MiB] (update/update_manifest.gd::MAX_PATCH_BYTES), sha256 64 lower-case hex digits, and no
# (from, to) pair twice. Any failure throws. Dot-sourcing this file only defines the functions.

# The one release version grammar. Every release-side version that reaches Compare-SpireVersion
# passes it first: tools/export-patch.ps1 (-BaseVersion and project.godot config/version),
# tools/update-manifest.ps1 (-Version, before anything is written) and Assert-UpdateManifest below
# (latest.version and each patch from/to, read back). This file is the only
# definition for the release-side patch and manifest scripts; tools/package.ps1 keeps one same-text copy
# (it does not dot-source this file), and the two must stay identical.
$SpireReleaseVersionCore = '[0-9]{1,9}\.[0-9]{1,9}(?:\.[0-9]{1,9})?(?:\.fix)?'

# True when $Value is exactly one release version (\z, not $: `$` also matches before a final LF).
function Test-SpireReleaseVersion {
    param([string]$Value)
    return $Value -cmatch ('^' + $SpireReleaseVersionCore + '\z')
}

# The one release-side version order: tools/export-patch.ps1, tools/update-manifest.ps1 (through
# Assert-UpdateManifest) and this file all call it. Within the release grammar it is the order of
# update/update_manifest.gd::compare, segment by segment: split on "."; a missing or empty segment is
# numeric 0 ("0.18" == "0.18.0"); a segment of only 0-9 is numeric, compared as a digit string with
# leading zeros dropped (more digits is larger, so no int64 overflow); any other segment is text,
# lower-cased, and sorts after every numeric segment ("0.18.3.fix" > "0.18.3"). Returns -1, 0 or 1.
# It serves the release grammar only: every input passed Test-SpireReleaseVersion, so text is
# ASCII and ToLowerInvariant plus CompareOrdinal equal Godot's to_lower and code point order there.
# Following Godot's full Unicode case table instead would turn the check red on an engine or .NET
# upgrade for versions no release can carry.
function Compare-SpireVersion {
    param([string]$Left, [string]$Right)
    $first = $Left.Split('.')
    $second = $Right.Split('.')
    for ($index = 0; $index -lt [Math]::Max($first.Count, $second.Count); $index++) {
        $a = Get-SpireVersionSegment $(if ($index -lt $first.Count) { $first[$index] } else { '' })
        $b = Get-SpireVersionSegment $(if ($index -lt $second.Count) { $second[$index] } else { '' })
        if ($a[0] -ne $b[0]) { return $(if ($a[0] -gt $b[0]) { 1 } else { -1 }) }
        if ($a[0] -eq 0 -and $a[1].Length -ne $b[1].Length) { return $(if ($a[1].Length -gt $b[1].Length) { 1 } else { -1 }) }
        $order = [string]::CompareOrdinal($a[1], $b[1])
        if ($order -ne 0) { return $(if ($order -gt 0) { 1 } else { -1 }) }
    }
    return 0
}

# @(0, canonical digits) for a numeric segment, @(1, lower-case text) otherwise.
function Get-SpireVersionSegment {
    param([string]$Value)
    $text = $Value.ToLowerInvariant()
    if (-not $text) { return , @(0, '0') }
    if ($text -cnotmatch '^[0-9]+\z') { return , @(1, $text) }
    $digits = $text.TrimStart('0')
    return , @(0, $(if ($digits) { $digits } else { '0' }))
}

# One named member of a JSON object element; a missing member or a wrong kind throws.
function Get-ManifestMember {
    param([Text.Json.JsonElement]$Element, [string]$Name, [Text.Json.JsonValueKind]$Kind, [string]$Place)
    foreach ($property in $Element.EnumerateObject()) {
        if ($property.Name -ceq $Name) {
            if ($property.Value.ValueKind -ne $Kind) { throw "manifest $Place.$Name is $($property.Value.ValueKind), not $Kind." }
            return $property.Value
        }
    }
    throw "manifest $Place.$Name is missing."
}

# -ParameterPrefix maps a manifest platform key to the generator's parameter prefix, so that the
# generator's message names -WindowsUrl/-AndroidMirror; without an entry the message names the
# manifest field alone. Returns the byte count.
function Assert-UpdateManifest {
    param([string]$Path, [hashtable]$ParameterPrefix = @{})
    $maximumBytes = 65536
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -eq 0 -or $bytes.Length -gt $maximumBytes) { throw "manifest is $($bytes.Length) bytes; the limit is $maximumBytes (-NotesFile is the free-length input)." }
    if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { throw 'manifest starts with a UTF-8 BOM.' }
    if ([Array]::IndexOf($bytes, [byte]13) -ge 0) { throw 'manifest contains CR; line ends must be LF.' }
    $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes)
    $document = [Text.Json.JsonDocument]::Parse($text, [Text.Json.JsonDocumentOptions]::new())
    try {
        $platforms = @($document.RootElement.GetProperty('platforms').EnumerateObject())
        if ($platforms.Count -eq 0) { throw 'manifest names no platform.' }
        $latestVersion = $document.RootElement.GetProperty('latest').GetProperty('version').GetString()
        if (-not (Test-SpireReleaseVersion $latestVersion)) { throw "manifest latest.version '$latestVersion' does not match the release version grammar." }
        foreach ($platform in $platforms) {
            $full = $platform.Value.GetProperty('full')
            foreach ($field in @('url', 'mirror')) {
                $link = $full.GetProperty($field).GetString()
                $place = $platform.Name + '.full.' + $field
                $subject = if ($ParameterPrefix.ContainsKey($platform.Name)) { '-' + $ParameterPrefix[$platform.Name] + $(if ($field -eq 'url') { 'Url' } else { 'Mirror' }) + " is not https:// ($place)" } else { "manifest $place is not https://" }
                if (-not $link.StartsWith('https://', [StringComparison]::Ordinal)) { throw "${subject}: $link" }
            }
            foreach ($member in $platform.Value.EnumerateObject()) {
                if ($member.Name -cne 'patches') { continue }
                $listed = "$($platform.Name).patches"
                if ($member.Value.ValueKind -ne [Text.Json.JsonValueKind]::Array) { throw "manifest $listed is not an array." }
                $pairs = @{}
                $index = 0
                foreach ($entry in $member.Value.EnumerateArray()) {
                    $place = "$listed[$index]"
                    if ($entry.ValueKind -ne [Text.Json.JsonValueKind]::Object) { throw "manifest $place is not an object." }
                    $from = (Get-ManifestMember $entry 'from' String $place).GetString()
                    $to = (Get-ManifestMember $entry 'to' String $place).GetString()
                    if (-not $from -or -not $to) { throw "manifest $place has an empty from or to." }
                    if (-not (Test-SpireReleaseVersion $from)) { throw "manifest $place.from '$from' does not match the release version grammar." }
                    if ($to -cne $latestVersion) { throw "manifest $place.to is '$to', not latest.version '$latestVersion'." }
                    if ((Compare-SpireVersion $to $from) -le 0) { throw "manifest $place.to '$to' is not newer than its from '$from'; the client never mounts such a patch." }
                    foreach ($field in @('url', 'mirror')) {
                        $link = (Get-ManifestMember $entry $field String $place).GetString()
                        $subject = if ($ParameterPrefix.ContainsKey($platform.Name)) { '-' + $ParameterPrefix[$platform.Name] + 'Patch' + $(if ($field -eq 'url') { 'Url' } else { 'Mirror' }) + " is not https:// ($place.$field)" } else { "manifest $place.$field is not https://" }
                        if (-not $link.StartsWith('https://', [StringComparison]::Ordinal)) { throw "${subject}: $link" }
                    }
                    $size = [long]0
                    if (-not (Get-ManifestMember $entry 'bytes' Number $place).TryGetInt64([ref]$size) -or $size -le 0 -or $size -gt 268435456) { throw "manifest $place.bytes must be a whole number from 1 to 268435456." }
                    # \z, not $: in .NET `$` also matches before a final line feed.
                    if ((Get-ManifestMember $entry 'sha256' String $place).GetString() -cnotmatch '^[0-9a-f]{64}\z') { throw "manifest $place.sha256 must be 64 lower-case hex digits." }
                    if ($pairs.ContainsKey("$from|$to")) { throw "manifest $listed names the pair $from -> $to twice." }
                    $pairs["$from|$to"] = $true
                    $index++
                }
            }
        }
    } finally { $document.Dispose() }
    return $bytes.Length
}
