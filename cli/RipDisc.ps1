# ==========================================
# ROWE DISC RIPPER (v1.6 - Windows Edition)
# ==========================================
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$Version  = "v1.6"
$MovieLib = "R:\Movies and TV\Movies\"
$TvLib    = "R:\Movies and TV\TV Shows\"
$TempMain = "C:\Temp"
$TempAlt  = "D:\Temp"

# Box-drawing characters (CP437 + UTF-8 safe)
$TL = [char]0x250C
$TR = [char]0x2510
$BL = [char]0x2514
$BR = [char]0x2518
$H  = [char]0x2500
$V  = [char]0x2502
$Line52 = ([string]$H) * 52

# ==========================================
# HELPERS
# ==========================================
function Get-FreeSpaceText {
    param([string]$Path)
    try {
        $drive = Get-PSDrive -Name $Path.Substring(0, 1) -ErrorAction Stop
        if ($null -ne $drive.Free) {
            return "$([math]::Round($drive.Free / 1GB, 1)) GB free"
        }
    } catch { }
    return "n/a"
}

function Get-OpticalStatus {
    try {
        $cd = Get-CimInstance -ClassName Win32_CDROMDrive -ErrorAction Stop | Select-Object -First 1
        if ($null -eq $cd) {
            return @{ Ready = $false; Dot = "-"; Color = "DarkGray"; Text = "No drive" }
        }
        if ($cd.MediaLoaded -and $cd.VolumeName) {
            return @{ Ready = $true; Dot = "*"; Color = "Green"; Text = $cd.VolumeName }
        } elseif ($cd.MediaLoaded) {
            return @{ Ready = $true; Dot = "*"; Color = "Green"; Text = "Disc detected ($($cd.Drive))" }
        } else {
            return @{ Ready = $false; Dot = "o"; Color = "Yellow"; Text = "No disc" }
        }
    } catch {
        return @{ Ready = $false; Dot = "-"; Color = "DarkGray"; Text = "Unavailable" }
    }
}

function Eject-Disc {
    try {
        $d = New-Object -ComObject IMAPI2.MsftDiscMaster2
        $dr = New-Object -ComObject IMAPI2.MsftDiscRecorder2
        $dr.InitializeDiscRecorder($d)
        $dr.EjectMedia()
        Write-Host "  [OK] Disc ejected" -ForegroundColor Green
    } catch {
        Write-Host "  [!] Could not eject disc" -ForegroundColor Yellow
    }
}

function Show-Splash {
    Clear-Host
    Write-Host ""
    Write-Host "$TL$Line52$TR" -ForegroundColor DarkGray
    Write-Host "$V                                                    $V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "     @@@@@  " -ForegroundColor White -NoNewline; Write-Host "///////                           " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "    @@@@@  " -ForegroundColor White -NoNewline; Write-Host "/////////                          " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "   @@@@@  " -ForegroundColor White -NoNewline; Write-Host "/////////    " -ForegroundColor DarkGray -NoNewline; Write-Host "Rowe Media Server      " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "  @@@@@  " -ForegroundColor White -NoNewline; Write-Host "///////       " -ForegroundColor DarkGray -NoNewline; Write-Host "Disc Ripper $Version       " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host " @@@@@  " -ForegroundColor White -NoNewline; Write-Host "////                                  " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "@@@@@  " -ForegroundColor White -NoNewline; Write-Host "///////                                " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V      " -ForegroundColor DarkGray -NoNewline; Write-Host "@@@@@ " -ForegroundColor White -NoNewline; Write-Host "///////////                             " -ForegroundColor DarkGray -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V                                                    $V" -ForegroundColor DarkGray
    Write-Host "$BL$Line52$BR" -ForegroundColor DarkGray
    Write-Host ""
    Start-Sleep -Milliseconds 1100
    Clear-Host
}

function Show-Home {
    param([int]$UseAltDrive)
    $activeTemp = if ($UseAltDrive -eq 0) { $TempMain } else { $TempAlt }
    $freeSpace  = Get-FreeSpaceText -Path $activeTemp
    $disc       = Get-OpticalStatus

    Clear-Host
    Write-Host ""
    Write-Host "$TL$H " -ForegroundColor DarkGray -NoNewline
    Write-Host "Rowe Disc Ripper " -ForegroundColor White -NoNewline
    Write-Host ("$Version " + (([string]$H) * 28)) -ForegroundColor DarkGray

    Write-Host "$V  Disc : " -ForegroundColor DarkGray -NoNewline
    Write-Host "$($disc.Dot) " -ForegroundColor $disc.Color -NoNewline
    Write-Host $disc.Text -ForegroundColor $(if ($disc.Ready) { "White" } else { "DarkGray" })

    Write-Host "$V  Temp : " -ForegroundColor DarkGray -NoNewline
    Write-Host $activeTemp -ForegroundColor Gray -NoNewline
    if ($UseAltDrive -eq 1) { Write-Host " [alt]" -ForegroundColor Yellow -NoNewline }
    Write-Host " ($freeSpace)" -ForegroundColor DarkGray
    Write-Host "$BL$Line52" -ForegroundColor DarkGray
    Write-Host ""

    Write-Host ("$TL$H Menu " + (([string]$H) * 45) + "$TR") -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "[m]" -ForegroundColor Green  -NoNewline; Write-Host " Movie                                         " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "[t]" -ForegroundColor Cyan   -NoNewline; Write-Host " TV Show                                       " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "[d]" -ForegroundColor Yellow -NoNewline; Write-Host " Toggle Temp Drive                             " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "[e]" -ForegroundColor White  -NoNewline; Write-Host " Eject Disc                                    " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "[q]" -ForegroundColor Red    -NoNewline; Write-Host " Quit                                          " -ForegroundColor White -NoNewline; Write-Host "$V" -ForegroundColor DarkGray
    Write-Host "$BL$Line52$BR" -ForegroundColor DarkGray
    Write-Host ""
}

function Show-ModeBox {
    param([string]$Title, [ConsoleColor]$Color)
    Clear-Host
    Write-Host ""
    Write-Host "$TL$Line52" -ForegroundColor DarkGray
    Write-Host "$V  " -ForegroundColor DarkGray -NoNewline
    Write-Host "$Title  " -ForegroundColor $Color -NoNewline
    Write-Host "(blank to go back)" -ForegroundColor DarkGray
    Write-Host "$BL$Line52" -ForegroundColor DarkGray
    Write-Host ""
}

function Show-Step {
    param([int]$Step, [int]$Total, [string]$Label)
    Write-Host ""
    Write-Host "  [$Step/$Total] " -ForegroundColor Cyan -NoNewline
    Write-Host $Label -ForegroundColor White
}

function Get-NextEpisodeNumber {
    param([string]$SeasonFolder, [int]$SeasonNum)
    $highest = 0
    if (Test-Path $SeasonFolder) {
        $regex = "S0*$SeasonNum`E(\d+)"
        foreach ($item in Get-ChildItem -Path $SeasonFolder -File -ErrorAction SilentlyContinue) {
            if ($item.Name -match $regex) {
                $ep = [int]$Matches[1]
                if ($ep -gt $highest) { $highest = $ep }
            }
        }
    }
    return ($highest + 1)
}

function Get-TrackDurationMinutes {
    param([string]$FilePath)
    $ffprobe = Get-Command ffprobe -ErrorAction SilentlyContinue
    if ($ffprobe) {
        try {
            $out = & ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$FilePath" 2>$null
            if ($out) { return [math]::Round(([double]$out) / 60.0, 1) }
        } catch { }
    }
    try {
        $shell = New-Object -ComObject Shell.Application
        $folder = $shell.Namespace((Split-Path $FilePath))
        $item = $folder.ParseName((Split-Path $FilePath -Leaf))
        $durStr = $folder.GetDetailsOf($item, 27)
        if ($durStr -match "^(\d+):(\d+):(\d+)$") {
            $mins = ([int]$Matches[1] * 60) + [int]$Matches[2] + ([int]$Matches[3] / 60.0)
            return [math]::Round($mins, 1)
        }
    } catch { }
    return $null
}

# ==========================================
# STARTUP & DEPENDENCY CHECKS
# ==========================================
Show-Splash

$finished = 0
$dDrive = 0
$lastShow = ""
$lastSeason = ""
$lastFilter = "1"

$makeMKVPath = "C:\Program Files (x86)\MakeMKV\makemkvcon.exe"
if (-not (Test-Path $makeMKVPath)) {
    Write-Host "Error: MakeMKV not found at $makeMKVPath" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    Exit
}
Set-Alias makemkv $makeMKVPath

$handBrakePath = "C:\Program Files\Handbrake\HandBrakeCLI.exe"
if (-not (Test-Path $handBrakePath)) {
    Write-Host "Error: HandBrakeCLI not found at $handBrakePath" -ForegroundColor Red
    Read-Host "Press Enter to exit"
    Exit
}
Set-Alias handbrake $handBrakePath

# ==========================================
# MAIN LOOP
# ==========================================
while ($finished -ne 1) {
    Show-Home -UseAltDrive $dDrive
    $choice = (Read-Host -Prompt "  >").ToLower()

    if ($choice -eq "m" -or $choice -eq "1") {
        # MOVIE MODE
        $inMode = $true
        while ($inMode) {
            Show-ModeBox -Title "Movie Mode" -Color Green

            $movie = Read-Host -Prompt "  Title"
            if ([string]::IsNullOrWhiteSpace($movie) -or $movie.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            $year = Read-Host -Prompt "  Year"
            if ($year.ToLower() -eq "back") { $inMode = $false; continue }

            $qualityInput = (Read-Host -Prompt "  Format (b = Blu-Ray, d = DVD)").ToLower()
            if ($qualityInput -eq "b") {
                $quality = "- 1080p"
            } elseif ($qualityInput -eq "d") {
                $quality = "- 480p"
            } else {
                Write-Host "`n  Invalid format. Use 'b' or 'd'." -ForegroundColor Red
                Start-Sleep -Milliseconds 1200
                continue
            }

            $title = "$movie $year $quality"
            $dir = if ($dDrive -ne 1) { $TempMain } else { $TempAlt }
            if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }

            $outFileName = ($title.ToLower().Replace("_", " ")) + ".mkv"
            $outFile = Join-Path -Path $dir -ChildPath $outFileName
            $yearDir = Join-Path -Path $MovieLib -ChildPath $year

            $discNow = Get-OpticalStatus
            Write-Host ""
            Write-Host ("$TL$H Ready " + (([string]$H) * 44)) -ForegroundColor DarkGray
            Write-Host "$V  Disc   : " -ForegroundColor DarkGray -NoNewline
            Write-Host "$($discNow.Dot) " -ForegroundColor $discNow.Color -NoNewline
            Write-Host $discNow.Text -ForegroundColor $(if ($discNow.Ready) { "White" } else { "DarkGray" })
            Write-Host "$V  Output : " -ForegroundColor DarkGray -NoNewline; Write-Host $outFileName -ForegroundColor White
            Write-Host "$V  Dest   : " -ForegroundColor DarkGray -NoNewline; Write-Host $yearDir -ForegroundColor DarkGray
            Write-Host "$BL$Line52" -ForegroundColor DarkGray
            Write-Host ""

            $action = ""
            while ($true) {
                if ((Get-OpticalStatus).Ready) {
                    $confirm = (Read-Host -Prompt "  Press Enter to start (c = edit, h = home)").ToLower()
                } else {
                    Write-Host "  No disc recognized - insert a disc first." -ForegroundColor Yellow
                    $confirm = (Read-Host -Prompt "  Press Enter to re-check (c = edit, h = home)").ToLower()
                }
                if ($confirm -eq "c" -or $confirm -eq "h") { $action = $confirm; break }
                if ((Get-OpticalStatus).Ready) { break }
            }
            if ($action -eq "c") { continue }
            if ($action -eq "h") { $inMode = $false; continue }

            $start = Get-Date

            Show-Step 1 5 "Extracting tracks with MakeMKV"
            makemkv mkv disc:0 all "$dir"
            $mkvTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Write-Host "  [OK] MakeMKV done ($mkvTime min)" -ForegroundColor Green

            Show-Step 2 5 "Selecting main feature"
            $file = Get-ChildItem $dir -Filter *.mkv | Sort-Object Length -Descending | Select-Object -First 1
            Write-Host "  Keeping $($file.Name)" -ForegroundColor DarkGray
            Get-ChildItem $dir | Where-Object { $_.Name -cne $file.Name } | Remove-Item

            Show-Step 3 5 "Ejecting disc"
            Eject-Disc

            Show-Step 4 5 "Transcoding with HandBrakeCLI"
            $startHandBrake = Get-Date
            handbrake -i $file.FullName -o $outFile --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
            $hbTime = [math]::Round(((Get-Date) - $startHandBrake).TotalMinutes, 2)
            Write-Host "  [OK] HandBrake done ($hbTime min)" -ForegroundColor Green

            Show-Step 5 5 "Moving to library & cleaning up"
            if (-not (Test-Path $yearDir)) { New-Item -ItemType Directory -Path $yearDir | Out-Null }
            try {
                Move-Item "$outFile" "$yearDir" -ErrorAction Stop
                Get-ChildItem $dir | Remove-Item
                Write-Host "  [OK] Moved to $yearDir\$outFileName" -ForegroundColor Green
            } catch {
                Write-Host "  [X] Move failed - temp files kept in $dir" -ForegroundColor Red
            }

            $totalTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Write-Host ""
            Write-Host "$TL$H " -ForegroundColor DarkGray -NoNewline
            Write-Host "[OK] Complete " -ForegroundColor Green -NoNewline
            Write-Host (([string]$H) * 36) -ForegroundColor DarkGray
            Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host $outFileName -ForegroundColor White
            Write-Host "$V  MakeMKV ${mkvTime}m | HandBrake ${hbTime}m | Total ${totalTime}m" -ForegroundColor DarkGray
            Write-Host "$BL$Line52" -ForegroundColor DarkGray
            Write-Host ""

            $retry = (Read-Host -Prompt "  [r] Another movie  [h] Home  [Enter] Exit").ToLower()
            if ($retry -eq "r") { continue }
            elseif ($retry -eq "h") { $inMode = $false }
            else { $inMode = $false; $finished = 1 }
        }

    } elseif ($choice -eq "t" -or $choice -eq "2") {
        # TV SHOW MODE
        $inMode = $true
        while ($inMode) {
            Show-ModeBox -Title "TV Show Mode" -Color Cyan

            if ($lastShow) {
                $showName = Read-Host -Prompt "  Show   [$lastShow]"
                if ([string]::IsNullOrWhiteSpace($showName)) { $showName = $lastShow }
            } else {
                $showName = Read-Host -Prompt "  Show"
            }
            if ([string]::IsNullOrWhiteSpace($showName) -or $showName.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            if ($lastSeason) {
                $seasonNumberInput = Read-Host -Prompt "  Season [$lastSeason]"
                if ([string]::IsNullOrWhiteSpace($seasonNumberInput)) { $seasonNumberInput = $lastSeason }
            } else {
                $seasonNumberInput = Read-Host -Prompt "  Season"
            }
            if ([string]::IsNullOrWhiteSpace($seasonNumberInput) -or $seasonNumberInput.ToLower() -eq "back") {
                $inMode = $false
                continue
            }

            $seasonNumInt = [int]$seasonNumberInput
            $seasonNumber = "Season $seasonNumInt"
            $seasonFolder = Join-Path -Path (Join-Path -Path $TvLib -ChildPath $showName) -ChildPath $seasonNumber

            $autoEp = Get-NextEpisodeNumber -SeasonFolder $seasonFolder -SeasonNum $seasonNumInt
            $startEpInput = Read-Host -Prompt "  Start Ep [$autoEp]"
            if ($startEpInput.ToLower() -eq "back") { $inMode = $false; continue }
            $startEp = if ([string]::IsNullOrWhiteSpace($startEpInput)) { $autoEp } else { [int]$startEpInput }

            $filterInput = Read-Host -Prompt "  Filter (1=Half-hr 15-35m, 2=Hour 35-65m, 3=All) [$lastFilter]"
            $filterChoice = if ([string]::IsNullOrWhiteSpace($filterInput)) { $lastFilter } else { $filterInput.Trim() }
            if ($filterChoice -eq "1") {
                $minMin = 15; $maxMin = 35; $filterLabel = "Half-hour (15-35m)"
            } elseif ($filterChoice -eq "2") {
                $minMin = 35; $maxMin = 65; $filterLabel = "Hour-long (35-65m)"
            } elseif ($filterChoice -eq "3") {
                $minMin = 0;  $maxMin = 0;  $filterLabel = "All tracks"
            } else {
                Write-Host "`n  Invalid filter. Use 1, 2, or 3." -ForegroundColor Red
                Start-Sleep -Milliseconds 1200
                continue
            }

            $lastShow = $showName
            $lastSeason = "$seasonNumInt"
            $lastFilter = $filterChoice

            $tempDir = if ($dDrive -ne 1) { $TempMain } else { $TempAlt }
            if (-not (Test-Path $tempDir)) { New-Item -ItemType Directory -Path $tempDir | Out-Null }

            $seasonPad = $seasonNumInt.ToString("D2")
            $epPad = $startEp.ToString("D2")

            $discNow = Get-OpticalStatus
            Write-Host ""
            Write-Host ("$TL$H Ready " + (([string]$H) * 44)) -ForegroundColor DarkGray
            Write-Host "$V  Disc   : " -ForegroundColor DarkGray -NoNewline
            Write-Host "$($discNow.Dot) " -ForegroundColor $discNow.Color -NoNewline
            Write-Host $discNow.Text -ForegroundColor $(if ($discNow.Ready) { "White" } else { "DarkGray" })
            Write-Host "$V  Output : " -ForegroundColor DarkGray -NoNewline; Write-Host "$showName - S${seasonPad}E${epPad}.mkv ..." -ForegroundColor White
            Write-Host "$V  Filter : " -ForegroundColor DarkGray -NoNewline; Write-Host $filterLabel -ForegroundColor Gray
            Write-Host "$V  Dest   : " -ForegroundColor DarkGray -NoNewline; Write-Host $seasonFolder -ForegroundColor DarkGray
            Write-Host "$BL$Line52" -ForegroundColor DarkGray
            Write-Host ""

            $action = ""
            while ($true) {
                if ((Get-OpticalStatus).Ready) {
                    $confirm = (Read-Host -Prompt "  Press Enter to start (c = edit, h = home)").ToLower()
                } else {
                    Write-Host "  No disc recognized - insert a disc first." -ForegroundColor Yellow
                    $confirm = (Read-Host -Prompt "  Press Enter to re-check (c = edit, h = home)").ToLower()
                }
                if ($confirm -eq "c" -or $confirm -eq "h") { $action = $confirm; break }
                if ((Get-OpticalStatus).Ready) { break }
            }
            if ($action -eq "c") { continue }
            if ($action -eq "h") { $inMode = $false; continue }

            if (-not (Test-Path $seasonFolder)) { New-Item -ItemType Directory -Path $seasonFolder | Out-Null }
            $start = Get-Date

            Show-Step 1 4 "Extracting tracks with MakeMKV"
            makemkv mkv disc:0 all "$tempDir"
            $mkvTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            Write-Host "  [OK] MakeMKV done ($mkvTime min)" -ForegroundColor Green

            Show-Step 2 4 "Ejecting disc"
            Eject-Disc

            Show-Step 3 4 "Filtering & transcoding episodes"
            $epNum = $startEp
            $filesProcessed = 0
            $skippedCount = 0
            foreach ($file in (Get-ChildItem $tempDir -Filter *.mkv | Sort-Object Name)) {
                $durMin = Get-TrackDurationMinutes -FilePath $file.FullName
                if ($minMin -gt 0 -and $null -ne $durMin) {
                    if ($durMin -lt $minMin -or $durMin -gt $maxMin) {
                        Write-Host "  Skipping $($file.Name) (${durMin}m)" -ForegroundColor DarkGray
                        $skippedCount++
                        continue
                    }
                }

                $curEpPad = $epNum.ToString("D2")
                $outName = "$showName - S${seasonPad}E${curEpPad}.mkv"
                $outFile = Join-Path -Path $tempDir -ChildPath $outName

                $durNote = if ($null -ne $durMin) { " (${durMin}m)" } else { "" }
                Write-Host "  Encoding ${outName}${durNote}..." -ForegroundColor DarkGray
                $startHandBrake = Get-Date
                handbrake -i $file.FullName -o $outFile --all-subtitles --audio 1,1,2,3,4,5,6,7,8,9,10,11
                $hbTime = [math]::Round(((Get-Date) - $startHandBrake).TotalMinutes, 2)
                Move-Item $outFile -Destination $seasonFolder
                Write-Host "  [OK] $outName done ($hbTime min)" -ForegroundColor Green
                $epNum++
                $filesProcessed++
            }

            Show-Step 4 4 "Cleaning up temporary files"
            if ($filesProcessed -gt 0) {
                Get-ChildItem $tempDir | Remove-Item
            } else {
                Write-Host "  [!] No tracks matched filter - temp files kept in $tempDir" -ForegroundColor Yellow
            }

            $totalTime = [math]::Round(((Get-Date) - $start).TotalMinutes, 2)
            $endEpPad = ($epNum - 1).ToString("D2")
            $epSummary = if ($filesProcessed -gt 1) { "S${seasonPad}E${epPad}-E${endEpPad}" } elseif ($filesProcessed -eq 1) { "S${seasonPad}E${epPad}" } else { "0 episodes" }
            Write-Host ""
            Write-Host "$TL$H " -ForegroundColor DarkGray -NoNewline
            Write-Host "[OK] Complete " -ForegroundColor Cyan -NoNewline
            Write-Host (([string]$H) * 36) -ForegroundColor DarkGray
            Write-Host "$V  " -ForegroundColor DarkGray -NoNewline; Write-Host "$showName - $epSummary " -ForegroundColor White -NoNewline; Write-Host "($skippedCount skipped)" -ForegroundColor DarkGray
            Write-Host "$V  $filesProcessed files | MakeMKV ${mkvTime}m | Total ${totalTime}m" -ForegroundColor DarkGray
            Write-Host "$BL$Line52" -ForegroundColor DarkGray
            Write-Host ""

            $retry = (Read-Host -Prompt "  [r] Next disc  [h] Home  [Enter] Exit").ToLower()
            if ($retry -eq "r") { continue }
            elseif ($retry -eq "h") { $inMode = $false }
            else { $inMode = $false; $finished = 1 }
        }

    } elseif ($choice -eq "d" -or $choice -eq "3") {
        if ($dDrive -eq 0) {
            $dDrive = 1
            Write-Host "`n  Temp drive -> $TempAlt" -ForegroundColor Yellow
        } else {
            $dDrive = 0
            Write-Host "`n  Temp drive -> $TempMain" -ForegroundColor Green
        }
        Start-Sleep -Milliseconds 900

    } elseif ($choice -eq "e" -or $choice -eq "4") {
        Write-Host ""
        Eject-Disc
        Start-Sleep -Seconds 1

    } elseif ($choice -eq "q") {
        $finished = 1

    } else {
        Write-Host "`n  Invalid choice." -ForegroundColor Red
        Start-Sleep -Milliseconds 900
    }
}
