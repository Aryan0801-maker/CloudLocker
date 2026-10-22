param(
  [Parameter(Mandatory=$true)][string]$InDir,
  [Parameter(Mandatory=$true)][string]$OutDir,
  [string]$ExtMode = "na",      # na | clear | fill | keep
  [string]$ExtName = "",
  [string]$ExtCompany = ""
)
$ErrorActionPreference = "Stop"

$ARYAN  = "Aryan Suthar (IU2341230251)"
$KHUSH  = "Khush Shah (IU2341230216)"
$AKSHAY = "Akshay Gajjare (IU2341230222)"
$GUIDE  = "Parth Nirmal"
$DESIG  = "Internal Guide"
$PROJ   = "CloudLocker"

if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }
Get-ChildItem -Path $InDir -Filter *.docx | ForEach-Object { Copy-Item $_.FullName (Join-Path $OutDir $_.Name) -Force }

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0

function FindRange($doc, [string]$text, [bool]$matchCase) {
  $r = $doc.Content.Duplicate
  $f = $r.Find
  [void]$f.ClearFormatting()
  [void]$f.Replacement.ClearFormatting()
  $f.Text = $text
  $f.MatchCase = $matchCase
  $f.MatchWildcards = $false
  $f.Forward = $true
  $f.Wrap = 0        # wdFindStop
  $f.Format = $false
  if ($f.Execute()) { return $r }
  return $null
}

function ReplaceAll { param($doc, [string]$find, [string]$repl, [bool]$mc = $false)
  $count = 0
  while ($true) {
    $r = FindRange $doc $find $mc
    if ($null -eq $r) { break }
    $r.Text = $repl
    $count++
    if ($count -gt 50) { throw "runaway replace: $find" }
  }
  if ($count -eq 0) { Write-Host "  [WARN] not found: <<$find>>" }
  else { Write-Host "  replaced $count x <<$find>>" }
}

function ReplaceFirst { param($doc, [string]$find, [string]$repl, [bool]$mc = $false)
  $r = FindRange $doc $find $mc
  if ($null -eq $r) { Write-Host "  [WARN] not found (1st): <<$find>>"; return }
  $r.Text = $repl
  Write-Host "  replaced 1st x <<$find>>"
}

function ReplaceFirstBR { param($doc, [string]$find, [string]$repl)
  # replaces first occurrence; $repl may contain ^l (manual line break) codes
  $r = $doc.Content.Duplicate
  $f = $r.Find
  [void]$f.ClearFormatting()
  [void]$f.Replacement.ClearFormatting()
  $f.Text = $find
  $f.MatchCase = $false
  $f.MatchWildcards = $false
  $f.Forward = $true
  $f.Wrap = 0
  $f.Format = $false
  $ok = $f.Execute($find, $false, $false, $false, $false, $false, $true, 0, $false, $repl, 1)  # wdReplaceOne
  if ($ok) { Write-Host "  replaced (line-break) <<$find>>" }
  else { Write-Host "  [WARN] not found (br): <<$find>>" }
}

function DupPara { param($doc, [string]$find, [bool]$mc = $false)
  $r = FindRange $doc $find $mc
  if ($null -eq $r) { throw "DupPara not found: $find" }
  $p = $r.Paragraphs.Item(1).Range
  $ins = $doc.Range($p.End, $p.End)
  $ins.FormattedText = $p.FormattedText
  Write-Host "  duplicated paragraph containing <<$find>>"
}

function Fill-00 {
  param($d)
  ReplaceAll $d "<Project Title>" $PROJ
  DupPara    $d "<Student Name2> (<Enrollment Number2>)"
  ReplaceFirst $d "<Student Name2> (<Enrollment Number2>)" $KHUSH
  ReplaceFirst $d "<Student Name2> (<Enrollment Number2>)" $AKSHAY
  ReplaceAll $d "<Student Name1> (<Enrollment Number1>)" $ARYAN
}

function Fill-01 {
  param($d, [string]$mode, [string]$ename, [string]$ecompany)
  ReplaceAll $d "<Project Title>" $PROJ
  # three student lines inside the "PREPARED BY" table cell (paragraph dup is illegal at cell end)
  $triple = $ARYAN + "^l" + $KHUSH + "^l" + $AKSHAY
  ReplaceFirstBR $d "<Student Name> (<Enrollment Number>)" $triple
  # external guide column
  switch ($mode) {
    "keep" { }
    "fill" {
      ReplaceAll $d "<Guide name>" $ename $true
      ReplaceAll $d "(<Company Name>)" "($ecompany)" $true
    }
    "clear" {
      ReplaceAll $d "<Guide name>" "" $true
      ReplaceAll $d "(<Company Name>)" "" $true
    }
    default {   # na
      ReplaceAll $d "<Guide name>" "Not Applicable" $true
      ReplaceAll $d "(<Company Name>)" "" $true
    }
  }
  # internal guide column
  ReplaceAll $d "<Guide Name>" $GUIDE $true
  ReplaceAll $d "<DESIGNATION>" $DESIG $true
}

function Fill-02 {
  param($d)
  ReplaceAll $d "<PROJECT NAME>" $PROJ
  ReplaceAll $d "<GUIDE NAMES>" $GUIDE
  DupPara    $d "<YOUR NAME>(<Enrollment Number>)"
  DupPara    $d "<YOUR NAME>(<Enrollment Number>)"
  ReplaceFirst $d "<YOUR NAME>(<Enrollment Number>)" $ARYAN
  ReplaceFirst $d "<YOUR NAME>(<Enrollment Number>)" $KHUSH
  ReplaceFirst $d "<YOUR NAME>(<Enrollment Number>)" $AKSHAY
  ReplaceAll $d "<GUIDE NAME>" $GUIDE $true
  ReplaceAll $d "<Designation>" $DESIG $true
}

function Fill-03 {
  param($d)
  ReplaceAll $d "<PROJECT NAME>" $PROJ
  ReplaceAll $d "<YOUR NAMES>" "Aryan Suthar, Khush Shah and Akshay Gajjare"
  ReplaceAll $d "<GUIDE NAME>" $GUIDE $true
  ReplaceAll $d "<DESIGNATION>" $DESIG $true
}

function Fill-04 {
  param($d, [string]$mode, [string]$ename, [string]$ecompany)
  ReplaceAll $d "<WRITE YOUR OWN CONTENT. BELOW CONTENT IS FOR YOUR REFERENCE>" ""
  switch ($mode) {
    "keep" { }
    "fill" {
      ReplaceAll $d "<Guide Name (Project Manager)>" $ename $true
      if ($ecompany -ne "") {
        ReplaceAll $d " and <Guide Name> of <Company Name>, Ahmedabad" ", of $ecompany, Ahmedabad" $true
      } else {
        ReplaceAll $d " and <Guide Name> of <Company Name>, Ahmedabad" "" $true
      }
    }
    default {   # na / clear: no company - thank the internal guide instead
      ReplaceAll $d "<Guide Name (Project Manager)> and <Guide Name> of <Company Name>, Ahmedabad, for providing us with the opportunity to work on this project and for their valuable" "our Internal Guide, Parth Nirmal, for providing us with the opportunity to work on this project and for the valuable"
      ReplaceAll $d "We also extend our appreciation to all the staff members of the company for their technical assistance" "We also extend our appreciation to all the faculty members of the Department of Computer Science and Engineering for their technical assistance"
    }
  }
  ReplaceAll $d "<Internal Guide Name>" $GUIDE
  ReplaceAll $d "<Your names>" "Aryan Suthar, Khush Shah, Akshay Gajjare"
  ReplaceAll $d "<enrollment number >" "IU2341230251, IU2341230216, IU2341230222"
  ReplaceAll $d "<branch>" "Computer Science and Engineering"
}

function Fill-08 {
  param($d)
  ReplaceAll $d "Survey Application" $PROJ
}

function Fill-09 {
  param($d)
  ReplaceFirst $d "<MAIN TITLE>" "Project Summary"
  ReplaceFirst $d "<MAIN TITLE>" "Project Purpose"
  ReplaceAll $d "<SUB TITLE>" "Objectives"
  ReplaceAll $d "MAIN TITLE 1" $PROJ
  ReplaceAll $d "MAIN TITLE 2" "Cloud-Based Digital Locker"
}

$jobs = @{
  "00" = $null
  "01" = "fill01"
  "02" = $null
  "03" = $null
  "04" = "fill04"
  "08" = $null
  "09" = $null
}

try {
  Get-ChildItem -Path $OutDir -Filter *.docx | Sort-Object Name | ForEach-Object {
    $path = $_.FullName
    $base = $_.Name.Substring(0,2)
    Write-Host ""
    Write-Host "=== $($_.Name)"
    $d = $word.Documents.Open($path, $false, $false)
    try {
      switch ($base) {
        "00" { Fill-00 $d }
        "01" { Fill-01 $d $ExtMode $ExtName $ExtCompany }
        "02" { Fill-02 $d }
        "03" { Fill-03 $d }
        "04" { Fill-04 $d $ExtMode $ExtName $ExtCompany }
        "08" { Fill-08 $d }
        "09" { Fill-09 $d }
        default { Write-Host "  (no placeholders - copied as-is)" }
      }
      $d.Save()
      Write-Host "  saved."
    } finally {
      $d.Close(0)
    }
  }
} finally {
  $word.Quit()
  [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}

Write-Host ""
Write-Host "FILL DONE"
