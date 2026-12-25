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

# Define where your Plex library is (final resting place)
$plex = "R:\Movies and TV\Movies\!Unsorted"


"Rowe DVD Ripper"
"---------------"
"Version 1.1 - Updated 9/29/2023"
"Make sure MakeMKV and Handbrake are both installed and up to date"
"Only use this tool for movies. TV shows need to be done separately"
" "
$user = Read-Host -Prompt "User"
$movie = Read-Host -Prompt "Movie title"
$year = Read-Host -Prompt "Release Year"
$title = $movie + " " + $year
$start = (Get-Date)

# Define a temporary directory to store the MKV files in for the current instance
$dir = "R:\Software\DVD Ripper\temp\" + $user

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
$baseName = $title #$file.BaseName
$outFile = "$dir\$baseName".ToLower() #-replace ".{4}$"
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
handbrake -i $file.FullName -o $outFile -s "1,2,3,4,5,6"

$v = [math]::Round(((Get-Date) - $starthandbrake).TotalMinutes, 2)
"Handbrake execution time: $v minutes"

"---------------"

"Moving file to Plex..."
" "
Move-Item "$outFile" "$plex"

"---------------"

"Cleaning up the directory..."
" "
Get-ChildItem $dir | Remove-Item

"---------------"

$v = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
"Process complete."
"Total process execution time: $v minutes"

" "
"Press Enter to Exit"
Read-Host