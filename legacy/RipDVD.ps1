Clear-Host
" "
"       @@@@@  ///////"
"      @@@@@  /////////"
"     @@@@@  /////////"
"    @@@@@  ///////"
"   @@@@@  ////"
"  @@@@@  ///////"
" @@@@@  ///////////"
" "
" Rowe Media Server"
" "
Start-Sleep -Seconds 1.5
Clear-Host

# Point to the makemkvcon.exe (https://www.makemkv.com/download/)
Set-Alias makemkv "C:\Program Files (x86)\MakeMKV\makemkvcon.exe"

# Point to the HandBrakeCLI.exe (https://handbrake.fr/downloads2.php)
Set-Alias handbrake "C:\Program Files\Handbrake\HandBrakeCLI.exe"

# Define where your library is
$library = "R:\Movies and TV\Movies\"

while($finished -ne 1){
    "Rowe DVD Ripper"
    "---------------"
    "Version 1.5"
    Write-Host "Only use this tool for movies. TV shows need to be done separately" -ForegroundColor Yellow
    " "
    $movie = Read-Host -Prompt "Movie title"
    $year = Read-Host -Prompt "Release Year"
    $title = $movie + " " + $year
    $start = (Get-Date)

    # Define a temporary directory to store the MKV files in for the current instance
    $dir = "C:/Temp/"

    "---------------"

    "Running MakeMKV process...";
    " "
    makemkv mkv disc:0 all "$dir"
    $v = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
    "MakeMKV execution time: $v minutes"

    "---------------"

    "Finding the largest file..."
    " "
    $file = Get-ChildItem $dir | Sort-Object Length -Descending | Select-Object -First 1
    $baseName = $title
    $outFile = "$dir\$baseName".ToLower()
    $outFile = $outFile.Replace("_", " ")
    $outFile += ".mp4"

    "---------------"

    "Deleting unnecessary files..."
    " "
    Get-ChildItem $dir | Where-Object{$_.Name -cne $file.Name} | Where-Object{Remove-Item $_.FullName -WhatIf}

    "---------------"

    "Ejecting Disk..."
    " "
    try {
        $d = New-Object -ComObject IMAPI2.MsftDiscMaster2
        $dr = New-Object -ComObject IMAPI2.MsftDiscRecorder2
        $dr.InitializeDiscRecorder($d)
        $dr.EjectMedia()
    } catch { }
    $starthandbrake = (Get-Date)

    "---------------"

    "Running Handbrake process..."
    " "
    handbrake -i $file.FullName -o $outFile

    $v = [math]::Round(((Get-Date) - $starthandbrake).TotalMinutes, 2)
    "Handbrake execution time: $v minutes"

    "---------------"

    "Moving file to Library..."
    " "
    # Create a year-specific directory if it doesn't exist
    $yearDir = Join-Path -Path $library -ChildPath $year
    if (-not (Test-Path $yearDir)) {
        New-Item -ItemType Directory -Path $yearDir
    }
    
    # Attempt to move the file into the year-specific directory
    try {
        Move-Item "$outFile" "$yearDir" -ErrorAction Stop
        $moveSuccess = $true
    } catch {
        $moveSuccess = $false
        Write-Host "Error: Failed to move the file to the library. Directory will not be cleaned up." -ForegroundColor Red
    }
    
    "---------------"
    
    if ($moveSuccess) {
        "Cleaning up the directory..."
        " "
        Get-ChildItem $dir | Remove-Item
    } else {
        Write-Host "Skipping cleanup to preserve temporary files." -ForegroundColor Yellow
    }

    "---------------"

    $v = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
    "Process complete."
    "Total process execution time: $v minutes"

    " "
    "Press Enter to Exit or type 'r' to Restart"
    $retry = Read-Host
    if ($retry -ne "r"){
        $finished++
    }else{
        Clear-Host
    }
}
$finished = 0