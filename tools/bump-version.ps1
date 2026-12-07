# Bumps LangFix's version: the `$LangFixVersion := "x.y.z"` line in LangFix.ahk is the single
# source of truth (it is shown in the tray tooltip and menu). Run it BEFORE zipping dist\LangFix.zip.
#
# THE STANDARD: C:\YairSahar_Business\Claude\docs\app-versioning.md. Reference
# implementation: Parenting_Facebook\tools\bump-version.ts (ported to PowerShell).
#
#   tools\bump-version.ps1               auto    CHANGELOG.md's top heading decides
#   tools\bump-version.ps1 patch|minor|major|none   explicit level wins
#   tools\bump-version.ps1 -DryRun       print the decision, write NOTHING
#   tools\bump-version.ps1 -Name         print only the version (for the zip name)
#
# AUTO, in order:
#   1. The top `## x.y.z` heading is ONE STEP UP from the current version -> that release is cut.
#   2. The heading IS the shipped version and code changed since it shipped (any path outside
#      docs/, compared with tag v<x.y.z>, else the commit that ADDED the version) -> write an
#      automatic PATCH entry ("No notes were written" + commit subjects) and cut it.
#   3. The heading IS the shipped version and nothing changed -> stay.
#   4. Anything else -> PATCH, said loudly, heading stamped to the number actually cut.
#
# THE COMMIT: only the release files (LangFix.ahk, CHANGELOG.md), BY PATHSPEC, even on a dirty
# tree. Refused when LangFix.ahk itself carried an uncommitted edit before the bump (the commit
# would sweep someone's code edit into a release). Annotated tag v<x.y.z>; pushed (best effort,
# said) only if the repo has a remote. Nothing here ever runs AutoHotkey or sends input.
param(
  [ValidateSet('auto','patch','minor','major','none')][string]$Level = 'auto',
  [switch]$DryRun,
  [switch]$Name
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$verPath = Join-Path $root 'LangFix.ahk'
$logPath = Join-Path $root 'CHANGELOG.md'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$AUTO_MAX = 25

function Git-Try([string[]]$a, $fallback = $null) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try {
    $out = & git -C $root @a 2>$null
    if ($LASTEXITCODE -ne 0) { return $fallback }
    return ($out | Out-String).Trim()
  } catch { return $fallback }
  finally { $ErrorActionPreference = $prev }
}
function Say([string]$m) { Write-Host "bump-version: $m" }
function Today { [datetime]::Now.ToString('dd/MM/yyyy', [Globalization.CultureInfo]::InvariantCulture) }

$headRx = '(?m)^##[ \t]+(\d+\.\d+\.\d+)(?=[ \t\r]|$)'

function Next-Versions([string]$v) {
  if ($v -notmatch '^(\d+)\.(\d+)\.(\d+)$') { return $null }
  $a = [int]$Matches[1]; $b = [int]$Matches[2]; $c = [int]$Matches[3]
  return @{ patch = "$a.$b.$($c+1)"; minor = "$a.$($b+1).0"; major = "$($a+1).0.0" }
}

# --- read ---------------------------------------------------------------------
$verText = [System.IO.File]::ReadAllText($verPath)
if ($verText -notmatch '(?m)^LangFixVersion\s*:=\s*"([^"]+)"') { throw 'bump-version: no LangFixVersion := "x.y.z" line in LangFix.ahk' }
$from = $Matches[1]
if ($Name) { Write-Output $from; return }
$steps = Next-Versions $from
if (-not $steps) { throw "bump-version: version `"$from`" is not plain x.y.z - bump it by hand" }

$hasLog = Test-Path $logPath
$logText = if ($hasLog) { [System.IO.File]::ReadAllText($logPath) } else { '' }
$nl = if ($logText -match "`r`n") { "`r`n" } else { "`n" }
$logChanged = $false
$files = @()   # what a release commit would carry

# Tree state BEFORE any write, or our own bump would be the dirt that blocks us.
$srcDirty = (Git-Try @('status','--porcelain','--','LangFix.ahk') '?') -ne ''
$otherDirt = @((Git-Try @('status','--porcelain') '') -split "`n" | Where-Object { $_.Trim() -ne '' -and $_.Substring(3).Trim() -notin @('LangFix.ahk','CHANGELOG.md') })

if ($Level -eq 'none') {
  Say "level `"none`" - staying on $from"
  if ($DryRun) { Say 'DRY RUN - nothing written'; return }
  return
}

# --- the heading ----------------------------------------------------------------
$m = [regex]::Match($logText, $headRx)
$heading = if ($m.Success) { $m.Groups[1].Value } else { $null }

# --- auto: did the code move since the version shipped? -------------------------
$autoWritten = $false
$why = ''
$to = $null; $lvl = $Level
if ($Level -eq 'auto') {
  if ($heading -eq $from) {
    $anchor = Git-Try @('rev-parse','-q','--verify',"refs/tags/v$from^{commit}") $null
    $via = 'tag'
    if (-not $anchor) {
      # no literal quotes: Windows PowerShell 5.1 strips them from native-command arguments
      $rx = 'LangFixVersion.{1,8}' + ($from -replace '\.','\.')
      # -G matches the commit that ADDED the version AND the one that later REMOVED it, so
      # accept only a commit where it is present at <sha> and absent at <sha>^.
      foreach ($c in @((Git-Try @('log','--format=%H','-G',$rx,'HEAD','--','LangFix.ahk') '') -split "`n")) {
        $c = $c.Trim(); if (-not $c) { continue }
        $atSha = Git-Try @('show',"${c}:LangFix.ahk") ''
        $atPar = Git-Try @('show',"${c}^:LangFix.ahk") ''
        if (($atSha -match $rx) -and -not ($atPar -match $rx)) { $anchor = $c; break }
      }
      $via = 'release-commit'
    }
    if (-not $anchor) {
      Say "no tag v$from and no commit sets it - cannot tell whether the code moved; no automatic entry"
    } else {
      Say "$from shipped at $($anchor.Substring(0,7)) ($via)"
      $changed = @((Git-Try @('diff','--name-only',$anchor,'HEAD') '') -split "`n" | ForEach-Object { $_.Trim() -replace '\\','/' } | Where-Object { $_ -ne '' -and -not $_.StartsWith('docs/') })
      if ($changed.Count -gt 0) {
        $subjects = @((Git-Try @('log','--format=%s',"$anchor..HEAD",'--','.',':(exclude)docs') '') -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' -and -not $_.StartsWith('chore(release)') })
        $shown = @($subjects | Select-Object -First $AUTO_MAX | ForEach-Object { "- $_" })
        $more = $subjects.Count - $shown.Count
        $body = @("## $($steps.patch)", '', '**No notes were written for this version.** The number went up automatically, because the code changed since the previous version. What went in, by commit:', '')
        $body += $(if ($shown.Count) { $shown } else { '- (no commits outside docs/)' })
        if ($more -gt 0) { $body += "- ...and $more more" }
        $block = ($body -join $nl) + $nl + $nl
        $logText = $logText.Substring(0, $m.Index) + $block + $logText.Substring($m.Index)
        $logChanged = $true; $autoWritten = $true
        Say "WARNING no CHANGELOG entry since $from, but the code changed since $($anchor.Substring(0,7)) ($($changed.Count) files outside docs/) - wrote an automatic ## $($steps.patch) entry ($($subjects.Count) commits, `"no notes written`")"
        $m = [regex]::Match($logText, $headRx); $heading = $m.Groups[1].Value
      }
    }
  }

  # resolve the level from the (possibly just written) heading
  if (-not $heading) {
    $lvl = 'patch'; $why = 'no "## x.y.z" heading in CHANGELOG.md - assuming a patch'
    Say "WARNING $why"
  } elseif ($heading -eq $from) {
    $lvl = 'stay'; $why = "CHANGELOG.md's top heading is still $from and nothing outside docs/ moved since it shipped"
  } elseif ($heading -eq $steps.patch) { $lvl = 'patch'; $why = "CHANGELOG.md's top heading $heading is one patch up" }
  elseif ($heading -eq $steps.minor) { $lvl = 'minor'; $why = "CHANGELOG.md's top heading $heading is a minor up" }
  elseif ($heading -eq $steps.major) { $lvl = 'major'; $why = "CHANGELOG.md's top heading $heading is a major up" }
  else {
    $lvl = 'patch'
    $why = "WARNING CHANGELOG.md's top heading is $heading, not one step from $from (patch $($steps.patch), minor $($steps.minor), major $($steps.major)) - cutting a patch and stamping the heading to it"
  }
  Say $why
  if ($lvl -eq 'stay') {
    Say "staying on $from - nothing to announce; the build re-cuts this version"
    if ($DryRun) { Say 'DRY RUN - nothing written' }
    return
  }
} else {
  $why = "explicit level $Level"
}

$to = $steps[$lvl]

# --- stamp the heading to the number being cut ----------------------------------
if ($hasLog -and $m.Success -and $heading -ne $to) {
  if ($heading -eq $from -and $to -ne $from) {
    Say "WARNING CHANGELOG.md's top entry is $heading, the version that already shipped - nothing was written for $to. NOT relabelled (that entry is not this release). Write the $to entry."
  } else {
    $g = $m.Groups[1]
    $logText = $logText.Substring(0, $g.Index) + $to + $logText.Substring($g.Index + $g.Length)
    $logChanged = $true
    Say "CHANGELOG.md heading $heading -> $to"
    $m = [regex]::Match($logText, $headRx)
  }
}
# Released line under the heading, once.
if ($hasLog -and $m.Success -and $m.Groups[1].Value -eq $to) {
  $eol = $logText.IndexOf("`n", $m.Index); if ($eol -lt 0) { $eol = $logText.Length }
  $rest = $logText.Substring($eol) -replace '^[\r\n]+',''
  if (-not $rest.StartsWith('*Released ')) {
    $sha = Git-Try @('rev-parse','--short','HEAD') $null
    $dot = [string][char]0x00B7
    $line = "*Released $(Today)$(if ($sha) { " $dot $sha" })*"
    $logText = $logText.Substring(0, $eol).TrimEnd("`r") + $nl + $nl + $line + $nl + $nl + $rest
    $logChanged = $true
  }
}

$files = @('LangFix.ahk'); if ($logChanged) { $files += 'CHANGELOG.md' }
$tag = "v$to"
Say "$from -> $to ($lvl; $why)"

$blocked = $srcDirty
$tagExists = [bool](Git-Try @('rev-parse','-q','--verify',"refs/tags/$tag") $null)
$remote = Git-Try @('remote') ''

if ($DryRun) {
  Say "DRY RUN - would write: $($files -join ', ')"
  if ($blocked) { Say 'DRY RUN - would NOT commit: LangFix.ahk had uncommitted edits before the bump' }
  elseif ($tagExists) { Say "DRY RUN - would NOT commit: tag $tag already exists" }
  else {
    $tail = if ($remote) { " and push the tag to $remote" } else { ' (no remote - not pushed)' }
    Say "DRY RUN - would commit ONLY $($files -join ', ') by pathspec (chore(release): $tag), tag $tag$tail"
    if ($otherDirt.Count) { Say "DRY RUN - tree is dirty ($($otherDirt.Count) other entries) - they would be left alone" }
  }
  Say 'DRY RUN - nothing written'
  return
}

# --- write ----------------------------------------------------------------------
$newVer = [regex]::Replace($verText, '(?m)^(LangFixVersion\s*:=\s*")[^"]+(")', { param($x) $x.Groups[1].Value + $to + $x.Groups[2].Value })
$b3 = [IO.File]::ReadAllBytes($verPath)[0..2]; $bom = $b3 -join ','
[System.IO.File]::WriteAllText($verPath, $newVer, (New-Object System.Text.UTF8Encoding($bom -eq '239,187,191')))
if ($logChanged) { [System.IO.File]::WriteAllText($logPath, $logText, $utf8) }

if ($blocked) {
  Say 'LangFix.ahk had uncommitted edits before the bump - bump NOT committed; this build will be stamped *'
  return
}
if ($tagExists) { Say "tag $tag already exists - bump NOT committed"; return }
if ($otherDirt.Count) { Say "tree is dirty ($($otherDirt.Count) other entries) - committing the release files ONLY ($($files -join ', '))" }

$okCom = $null -ne (Git-Try (@('commit','-m',"chore(release): $tag",'--') + $files) $null)
$okTag = $okCom -and ($null -ne (Git-Try @('tag','-a',$tag,'-m',$tag) $null))
if (-not ($okCom -and $okTag)) { Say 'git refused the release commit/tag - bump left uncommitted'; return }
Say "committed and tagged $tag"

if ($remote) {
  $env:GIT_TERMINAL_PROMPT = '0'
  $p = Start-Process git -ArgumentList @('-C',"`"$root`"",'push',($remote -split "`n")[0].Trim(),"refs/tags/$tag") -NoNewWindow -PassThru -RedirectStandardError ([IO.Path]::GetTempFileName())
  if ($p.WaitForExit(30000) -and $p.ExitCode -eq 0) { Say "pushed tag $tag" }
  else { if (-not $p.HasExited) { $p.Kill() }; Say "WARNING could not push tag $tag - push it later" }
} else { Say 'no remote - tag not pushed' }
