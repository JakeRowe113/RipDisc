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
$library = "R:\Movies and TV\TV Shows\"

while ($finished -ne 1) {
    "Rowe TV Show Ripper"
    "--------------------"
    "Version 1.1"
    "Processing each track as a separate file."
    " "

    # Prompt for show name, season number, and disk number
    $showName = Read-Host -Prompt "Enter the TV Show name"
    $seasonNumberInput = Read-Host -Prompt "Enter the season number (as a digit)"
    $seasonNumber = "Season $seasonNumberInput"
    $diskNumber = Read-Host -Prompt "Enter the Disk number"

    # Set target directory to include the season folder
    $seasonFolder = Join-Path -Path (Join-Path -Path $library -ChildPath $showName) -ChildPath $seasonNumber
    if (-not (Test-Path $seasonFolder)) {
        New-Item -ItemType Directory -Path $seasonFolder
    }

    # Define a temporary directory to store intermediate files
    $tempDir = "C:/Temp"
    if (-not (Test-Path $tempDir)) {
        New-Item -ItemType Directory -Path $tempDir
    }

    $start = (Get-Date)

    "--------------------"

    "Running MakeMKV to pull all tracks from the disc..."
    " "
    makemkv mkv disc:0 all "$tempDir"
    $v = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
    "MakeMKV execution time: $v minutes"

    "--------------------"

    "Processing each track with HandBrake..."
    " "
    # Process each MKV file in the temp directory
    $fileNumber = 1
    foreach ($file in Get-ChildItem $tempDir -Filter *.mkv) {
        $baseName = "$showName Disk$diskNumber File$fileNumber"
        $outFile = Join-Path -Path $tempDir -ChildPath "$baseName.mkv"

        $startHandBrake = (Get-Date)
        handbrake -i $file.FullName -o $outFile
        $v = [math]::Round(((Get-Date) - $startHandBrake).TotalMinutes, 2)
        "Handbrake execution time for File $fileNumber $v minutes"

        "--------------------"

        "Moving File $fileNumber to the season folder..."
        Move-Item $outFile -Destination $seasonFolder

        # Increment the file number for naming purposes
        $fileNumber++
    }

    "--------------------"

    "Cleaning up temporary files..."
    " "
    Get-ChildItem $tempDir | Remove-Item

    "--------------------"

    $v = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
    "Process complete."
    "Total process execution time: $v minutes"

    " "
    "Press Enter to Exit or type 'r' to Restart"
    $retry = Read-Host
    if ($retry -ne "r") {
        $finished++
    } else {
        Clear-Host
    }
}

$finished = 0