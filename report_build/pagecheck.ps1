# Probe: confirm Word's own view of logical (adjusted) page numbers per section.
param([string]$DocFile = "$PWD\CloudLocker_Project_Report.docx")

$word = New-Object -ComObject Word.Application
$word.Visible = $false
try {
    $doc = $word.Documents.Open($DocFile, $false, $true)
    Write-Output "PAGES: $($doc.ComputeStatistics(2)) SECTIONS: $($doc.Sections.Count)"
    for ($i = 1; $i -le $doc.Sections.Count; $i++) {
        $s = $doc.Sections.Item($i)
        # wdActiveEndAdjustedPageNumber = 1, wdActiveEndPageNumber = 3
        $adj = $s.Range.Information(1)
        $ftr = $s.Footers.Item(1).Range.Text -replace "[\r\a]", " "
        $restart = $s.Footers.Item(1).PageNumbers.RestartNumberingAtSection
        $start = $s.Footers.Item(1).PageNumbers.StartingNumber
        Write-Output ("SEC {0} | adjPage={1} restart={2} start={3} | ftr='{4}'" -f $i, $adj, $restart, $start, $ftr.Trim())
        [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($s)
    }
    $doc.Close($false)
} finally {
    $word.Quit()
    [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($word)
}
