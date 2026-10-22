param(
  [Parameter(Mandatory=$true)][string]$InDir,
  [Parameter(Mandatory=$true)][string]$OutFile
)
$ErrorActionPreference = "Stop"

$files = @(Get-ChildItem -Path $InDir -Filter *.docx | Sort-Object Name)
if ($files.Count -lt 2) { throw "need at least 2 files" }

$word = New-Object -ComObject Word.Application
$word.Visible = $false
$word.DisplayAlerts = 0

try {
  $base = $word.Documents.Open($files[0].FullName, $false, $true)
  try {
    foreach ($f in ($files | Select-Object -Skip 1)) {
      $end = $base.Content
      [void]$end.Collapse(0)          # wdCollapseEnd
      $end.InsertBreak(2)             # wdSectionBreakNextPage -> new section starts
      $end = $base.Content
      [void]$end.Collapse(0)
      $end.InsertFile($f.FullName)    # content into the new section
      Write-Host ("inserted: " + $f.Name + "  sections now: " + $base.Sections.Count)
    }

    if ($base.Sections.Count -ne $files.Count) {
      throw ("section count mismatch: got " + $base.Sections.Count + " expected " + $files.Count)
    }

    $base.SaveAs2($OutFile, 16)   # wdFormatDocumentDefault = .docx
    Write-Host ("SAVED: " + $OutFile)
    Write-Host ("sections: " + $base.Sections.Count + "  pages: " + $base.ComputeStatistics(2))
  } finally {
    $base.Close(0)
  }
} finally {
  $word.Quit()
  [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}

Write-Host "MERGE DONE"
