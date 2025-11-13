#requires -Version 5.1

<#
.SYNOPSIS
    Get-CDPInfo - Cisco Discovery Protocol Information Retriever
    
.DESCRIPTION
    WPF-based utility to retrieve Cisco Discovery Protocol (CDP) information
    from remote network devices via PowerShell Remoting or CIM queries.
    
.PARAMETER ComputerName
    The target device IP address or hostname
    
.PARAMETER Credential
    PSCredential object for authentication
    
.PARAMETER Protocol
    Connection protocol: 'CIM' (WMI/CIM) or 'SSH' (for network devices)
    
.EXAMPLE
    .\Get-CDPInfo.ps1
#>

param(
    [Parameter(ValueFromPipeline = $false)]
    [string]$ComputerName,
    
    [Parameter(ValueFromPipeline = $false)]
    [PSCredential]$Credential,
    
    [Parameter(ValueFromPipeline = $false)]
    [ValidateSet('CIM', 'SSH', 'WMI')]
    [string]$Protocol = 'CIM'
)

# ============================================================================
# XAML Definition für WPF GUI
# ============================================================================

# Load required assemblies
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName PresentationFramework

## XAML wird extern geladen aus ui\Get-CDPInfo.xaml
$scriptDir = Split-Path -Path $MyInvocation.MyCommand.Definition -Parent
$xamlPath = Join-Path $scriptDir 'ui\Get-CDPInfo.xaml'
if (-not (Test-Path $xamlPath)) {
    Write-Error "XAML file not found: $xamlPath"
    exit 1
}

$xamlDefinition = Get-Content -Raw -Path $xamlPath

# ============================================================================
# PowerShell-Funktionen für CDP-Abfragen
# ============================================================================

function Test-DeviceConnectivity {
    <#
    .SYNOPSIS
        Testet die Erreichbarkeit des Zielgeräts
    .PARAMETER ComputerName
        Der Zielgerät IP oder Hostname
    .PARAMETER Port
        Der zu verwendende Port
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComputerName,
        
        [Parameter(Mandatory = $false)]
        [int]$Port = 22,
        
        [Parameter(Mandatory = $false)]
        [int]$TimeoutMs = 3000
    )
    
    try {
        $tcpConnection = New-Object System.Net.Sockets.TcpClient
        $asyncResult = $tcpConnection.BeginConnect($ComputerName, $Port, $null, $null)
        $wait = $asyncResult.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        
        if ($wait) {
            $tcpConnection.EndConnect($asyncResult)
            return $true
        }
        return $false
    }
    catch {
        Write-Verbose "Connection test failed: $_"
        return $false
    }
    finally {
        $tcpConnection.Close()
    }
}

function Get-CDPNeighbor {
    <#
    .SYNOPSIS
        Ruft CDP-Nachbar-Informationen vom Zielgerät ab
    .PARAMETER ComputerName
        Der Zielgerät IP oder Hostname
    .PARAMETER Credential
        PSCredential für Authentifizierung
    .PARAMETER Protocol
        Verbindungsprotokoll (CIM, SSH, WMI)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ComputerName,
        
        [Parameter(Mandatory = $false)]
        [PSCredential]$Credential,
        
        [Parameter(Mandatory = $false)]
        [ValidateSet('CIM', 'SSH', 'WMI', 'Direct')]
        [string]$Protocol = 'CIM'
    )
    
    try {
        Write-Verbose "Querying CDP information from $ComputerName using $Protocol"
        
        switch ($Protocol) {
            'CIM' {
                $cimParams = @{
                    ComputerName = $ComputerName
                    ErrorAction  = 'Stop'
                }
                if ($Credential) { $cimParams['Credential'] = $Credential }
                
                # Hostname abrufen
                $computerInfo = Get-CimInstance -ClassName Win32_ComputerSystem @cimParams
                $hostname = $computerInfo.Name
                
                # Netzwerk-Adapter mit IP und MAC abrufen
                $netAdapters = Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration @cimParams | 
                    Where-Object { $_.IPEnabled -and $null -ne $_.IPAddress } |
                    ForEach-Object {
                        $macAddr = (Get-CimInstance -ClassName Win32_NetworkAdapter @cimParams | 
                            Where-Object { $_.InterfaceIndex -eq $_.InterfaceIndex }).MACAddress
                        
                        [PSCustomObject]@{
                            Hostname  = $hostname
                            IPAddress = ($_.IPAddress | Select-Object -First 1)
                            MACAddress = $macAddr
                            Description = $_.Description
                        }
                    }
                
                return @{
                    Status    = 'Success'
                    DeviceIP  = $ComputerName
                    Protocol  = 'CIM'
                    Data      = $netAdapters
                    Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                }
            }
            'SSH' {
                # SSH-Abfrage würde über Invoke-Command erfolgen
                Write-Verbose "SSH protocol selected"
                return @{
                    Status    = 'Pending'
                    DeviceIP  = $ComputerName
                    Protocol  = 'SSH'
                    Message   = 'SSH connection requires proper network setup'
                    Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                }
            }
            'WMI' {
                # WMI-Abfrage
                $wmiParams = @{
                    ComputerName = $ComputerName
                    ErrorAction  = 'Stop'
                }
                if ($Credential) { $wmiParams['Credential'] = $Credential }
                
                $netAdapters = Get-WmiObject Win32_NetworkAdapter @wmiParams
                
                return @{
                    Status    = 'Success'
                    DeviceIP  = $ComputerName
                    Protocol  = 'WMI'
                    Data      = $netAdapters
                    Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                }
            }
            'Direct' {
                # Direkte Abfrage vom lokalen System
                $netAdapters = Get-NetAdapter -ErrorAction Stop
                
                return @{
                    Status    = 'Success'
                    DeviceIP  = 'localhost'
                    Protocol  = 'Direct'
                    Data      = $netAdapters
                    Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                }
            }
        }
    }
    catch {
        return @{
            Status    = 'Error'
            DeviceIP  = $ComputerName
            Protocol  = $Protocol
            Error     = $_.Exception.Message
            Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        }
    }
}

function Format-CDPOutput {
    <#
    .SYNOPSIS
        Formatiert CDP-Daten für die Anzeige
    .PARAMETER Data
        Die zu formatierenden CDP-Daten
    .PARAMETER Format
        Ausgabeformat (Table, List, JSON)
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $Data,
        
        [Parameter(Mandatory = $false)]
        [ValidateSet('Table', 'List', 'JSON')]
        [string]$Format = 'Table'
    )
    
    try {
        switch ($Format) {
            'JSON' {
                return $Data | ConvertTo-Json -Depth 4
            }
            'List' {
                return $Data | Format-List | Out-String
            }
            'Table' {
                return $Data | Format-Table -AutoSize | Out-String
            }
        }
    }
    catch {
        return "Error formatting output: $_"
    }
}

# ============================================================================
# WPF GUI Initialisierung und Event Handling
# ============================================================================

try {
    # Lade notwendige .NET Assemblies
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase
    
    # Parse XAML
    $xamlReader = New-Object System.Xml.XmlNodeReader ([xml]$xamlDefinition)
    $window = [Windows.Markup.XamlReader]::Load($xamlReader)
    
    # Referenzen zu UI-Elementen
    $textBoxComputerName = $window.FindName("TextBox_ComputerName")
    $placeholderComputerName = $window.FindName("Placeholder_ComputerName")
    $textBoxUsername = $window.FindName("TextBox_Username")
    $placeholderUsername = $window.FindName("Placeholder_Username")
    $passwordBoxPassword = $window.FindName("PasswordBox_Password")
    $placeholderPassword = $window.FindName("Placeholder_Password")
    $buttonConnect = $window.FindName("Button_Connect")
    $buttonClear = $window.FindName("Button_Clear")
    $buttonCopy = $window.FindName("Button_Copy")
    $textBlockCopyIcon = $window.FindName("TextBlock_CopyIcon")
    $textBoxResults = $window.FindName("TextBox_Results")
    $progressBar = $window.FindName("ProgressBar_Main")
    $statusBarText = $window.FindName("StatusBar_Text")
    $textBlockProgress = $window.FindName("TextBlock_Progress")
    
    # Event Handler: Query Device Button
    $buttonConnect.Add_Click({
        try {
            $statusBarText.Text = "Verbindung wird aufgebaut..."
            $progressBar.Value = 0
            $textBlockProgress.Text = "0%"
            $textBoxResults.Text = "Initiiere Verbindung...[$(Get-Date -Format 'HH:mm:ss')]`n"
            
            $computerName = $textBoxComputerName.Text
            if ([string]::IsNullOrWhiteSpace($computerName)) {
                $textBoxResults.Text = "❌ FEHLER: Bitte geben Sie eine IP-Adresse oder einen Hostnamen ein."
                $statusBarText.Text = "Bereit (Fehler)"
                $progressBar.Value = 0
                $textBlockProgress.Text = "0%"
                return
            }
            
            # Credentials vorbereiten: nur verwenden wenn beide Felder gefüllt sind
            $statusBarText.Text = "Rufe Geräteinformationen ab..."
            $progressBar.Value = 50
            $textBlockProgress.Text = "50%"
            
            $credential = $null
            $username = $textBoxUsername.Text.Trim()
            $password = $passwordBoxPassword.Password
            
            if (-not [string]::IsNullOrWhiteSpace($username) -and -not [string]::IsNullOrWhiteSpace($password)) {
                $securePassword = ConvertTo-SecureString $password -AsPlainText -Force
                $credential = New-Object PSCredential($username, $securePassword)
            }
            
            # CIM-Abfrage durchführen
            $result = Get-CDPNeighbor -ComputerName $computerName -Credential $credential -Protocol 'CIM'
            
            $progressBar.Value = 75
            $textBlockProgress.Text = "75%"
            
            # Überprüfe Ergebnis
            if ($result.Status -eq 'Success' -and $result.Data -and $result.Data.Count -gt 0) {
                # Formatiere die Ausgabe
                $formattedOutput = Format-CDPOutput -Data $result -Format 'Table'
                $textBoxResults.Text = "✅ Abfrage erfolgreich:`n`n" + $formattedOutput
                $statusBarText.Text = "Abfrage erfolgreich abgeschlossen"
            }
            else {
                $errorMsg = if ($result.Error) { $result.Error } else { "Keine aktiven Netzwerk-Adapter gefunden" }
                $textBoxResults.Text = "❌ FEHLER: $errorMsg"
                $statusBarText.Text = "Bereit (Fehler)"
            }
            
            $progressBar.Value = 100
            $textBlockProgress.Text = "100%"
        }
        catch {
            $textBoxResults.Text = "❌ FEHLER: $($_.Exception.Message)`n`nDetails: $($_.InvocationInfo.PositionMessage)"
            $statusBarText.Text = "Bereit (Fehler)"
            $progressBar.Value = 0
            $textBlockProgress.Text = "0%"
        }
    })
    
    # Event Handler: Clear Button
    $buttonClear.Add_Click({
        $textBoxComputerName.Text = ""
        $textBoxUsername.Text = ""
        $passwordBoxPassword.Password = ""
        $textBoxResults.Text = ""
        $progressBar.Value = 0
        $textBlockProgress.Text = "0%"
        $statusBarText.Text = "Bereit"
    })

    # Placeholder visibility handlers
    if ($placeholderComputerName) {
        # Initialisiere Sichtbarkeit auf Basis des aktuellen TextBox-Inhalts
        if ([string]::IsNullOrWhiteSpace($textBoxComputerName.Text)) {
            $placeholderComputerName.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $placeholderComputerName.Visibility = [System.Windows.Visibility]::Collapsed
        }
        # Füge Event-Handler hinzu
        $textBoxComputerName.Add_GotFocus({ 
            $placeholderComputerName.Visibility = [System.Windows.Visibility]::Collapsed 
        })
        $textBoxComputerName.Add_LostFocus({ 
            if ([string]::IsNullOrWhiteSpace($textBoxComputerName.Text)) { 
                $placeholderComputerName.Visibility = [System.Windows.Visibility]::Visible 
            } else {
                $placeholderComputerName.Visibility = [System.Windows.Visibility]::Collapsed
            }
        })
    }
    if ($placeholderUsername) {
        if ([string]::IsNullOrWhiteSpace($textBoxUsername.Text)) {
            $placeholderUsername.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $placeholderUsername.Visibility = [System.Windows.Visibility]::Collapsed
        }
        $textBoxUsername.Add_GotFocus({ $placeholderUsername.Visibility = [System.Windows.Visibility]::Collapsed })
        $textBoxUsername.Add_LostFocus({ if ([string]::IsNullOrWhiteSpace($textBoxUsername.Text)) { $placeholderUsername.Visibility = [System.Windows.Visibility]::Visible } })
    }
    if ($placeholderPassword) {
        if ([string]::IsNullOrEmpty($passwordBoxPassword.Password)) {
            $placeholderPassword.Visibility = [System.Windows.Visibility]::Visible
        } else {
            $placeholderPassword.Visibility = [System.Windows.Visibility]::Collapsed
        }
        $passwordBoxPassword.Add_GotFocus({ $placeholderPassword.Visibility = [System.Windows.Visibility]::Collapsed })
        $passwordBoxPassword.Add_LostFocus({ if ([string]::IsNullOrEmpty($passwordBoxPassword.Password)) { $placeholderPassword.Visibility = [System.Windows.Visibility]::Visible } })
    }

    # Copy button handler for results
    if ($buttonCopy) {
        $buttonCopy.Add_Click({
            $clipText = $textBoxResults.Text
            if (-not [string]::IsNullOrEmpty($clipText)) {
                try {
                    [System.Windows.Forms.Clipboard]::SetText($clipText)
                    $statusBarText.Text = "In Zwischenablage kopiert"
                }
                catch {
                    $statusBarText.Text = "Kopieren fehlgeschlagen: $($_.Exception.Message)"
                    return
                }
                
                # visual feedback: change icon to check-mark briefly (non-blocking)
                if ($textBlockCopyIcon) {
                    $origText = $textBlockCopyIcon.Text
                    $origFont = $textBlockCopyIcon.FontFamily
                    
                    try {
                        $textBlockCopyIcon.FontFamily = 'Segoe MDL2 Assets'
                        $textBlockCopyIcon.Text = [char]0xE73E
                        
                        $timer = New-Object System.Timers.Timer 900
                        $timer.AutoReset = $false
                        $timer.Add_Elapsed({
                            try {
                                $window.Dispatcher.Invoke({
                                    if ($textBlockCopyIcon -ne $null) {
                                        $textBlockCopyIcon.Text = $origText
                                        $textBlockCopyIcon.FontFamily = $origFont
                                    }
                                })
                            } catch {}
                            finally { $timer.Dispose() }
                        })
                        $timer.Start()
                    } catch {
                        # Animation error does not affect copy success message
                    }
                }
            }
            else {
                $statusBarText.Text = "Keine Daten zum Kopieren"
            }
        })
    }
    
    # Zeige das Fenster
    $window.ShowDialog() | Out-Null
}
catch {
    Write-Error "Failed to initialize WPF GUI: $_"
    Write-Error $_.InvocationInfo.PositionMessage
    exit 1
}

