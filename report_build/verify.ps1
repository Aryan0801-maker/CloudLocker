param(
  [Parameter(Mandatory=$true)][string]$DocFile
)
$ErrorActionPreference = "Stop"

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0

try {
  $d = $word.Documents.Open($DocFile, $false, $true)
  try {
    $pages = $d.ComputeStatistics(2)   # wdStatisticPages
    $secs  = $d.Sections.Count
    Write-Host "PAGES: $pages   SECTIONS: $secs"

    for ($i = 1; $i -le $secs; $i++) {
      $s = $d.Sections.Item($i)
      $h = ""
      $f = ""
      for ($j = 1; $j -le 3; $j++) {
        $hh = $s.Headers.Item($j)
        if ($hh.Exists -and $hh.Range.Text.Trim() -ne "") {
          $t = $hh.Range.Text -replace "[\r\a]", " "
          if ($t.Length -gt 60) { $t = $t.Substring(0, 60) }
          $h += "[h${j}: $t] "
        }
        $ff = $s.Footers.Item($j)
        if ($ff.Exists -and $ff.Range.Text.Trim() -ne "") {
          $t = $ff.Range.Text -replace "[\r\a]", " "
          if ($t.Length -gt 60) { $t = $t.Substring(0, 60) }
          $f += "[f${j}: $t] "
        }
      }
      # first line of the section body for identification
      $first = $s.Range.Text -replace "[\r\a]", " "
      if ($first.Length -gt 70) { $first = $first.Substring(0, 70) }
      Write-Host ("SEC $i | body: $first")
      Write-Host ("       | H: $h")
      Write-Host ("       | F: $f")
    }

    # leftover placeholder scan
    $patterns = @(
      "<Project Title>", "<Student Name", "<Enrollment Number", "<Guide name>", "<Guide Name",
      "<Company Name>", "<DESIGNATION>", "<Designation>", "<PROJECT NAME>", "<GUIDE NAME",
      "<GUIDE NAMES>", "<YOUR NAME", "<YOUR NAMES>", "<Internal Guide Name>", "<Your names>",
      "<enrollment number", "<branch>", "<WRITE YOUR OWN", "<MAIN TITLE>", "<SUB TITLE>",
      "MAIN TITLE 1", "MAIN TITLE 2", "Survey Application"
    )
    Write-Host ""
    Write-Host "PLACEHOLDER SCAN:"
    $leftover = 0
    foreach ($p in $patterns) {
      $r = $d.Content.Duplicate
      $fnd = $r.Find
      [void]$fnd.ClearFormatting()
      $fnd.Text = $p
      $fnd.MatchCase = $false
      $fnd.MatchWildcards = $false
      $fnd.Forward = $true
      $fnd.Wrap = 0
      if ($fnd.Execute()) {
        Write-Host "  LEFTOVER: $p"
        $leftover++
      }
    }
    if ($leftover -eq 0) { Write-Host "  none - all placeholders replaced" }

    # key info present?
    Write-Host ""
    Write-Host "INFO SCAN:"
    foreach ($p in @("CloudLocker", "Aryan Suthar (IU2341230251)", "Khush Shah (IU2341230216)", "Akshay Gajjare (IU2341230222)", "Parth Nirmal")) {
      $r = $d.Content.Duplicate
      $fnd = $r.Find
      [void]$fnd.ClearFormatting()
      $fnd.Text = $p
      $fnd.MatchCase = $true
      $fnd.MatchWildcards = $false
      $fnd.Forward = $true
      $fnd.Wrap = 0
      if ($fnd.Execute()) { Write-Host "  FOUND: $p" }
      else { Write-Host "  MISSING: $p" }
    }
  } finally {
    $d.Close(0)
  }
} finally {
  $word.Quit()
  [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
