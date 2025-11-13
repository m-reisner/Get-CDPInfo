# AI Coding Instructions for Get-CDPInfo

## Project Overview
**Get-CDPInfo** is a PowerShell utility for retrieving Cisco Discovery Protocol (CDP) information from remote clients. This is a WPF tool designed to query and display CDP data from remote clients.

## Architecture & Key Concepts

### Core Purpose
- Single-file utility (`Get-CDPInfo.ps1`) that acts as a standalone PowerShell cmdlet/script
- WPF will be used for the graphical user interface (GUI). The logic for fetching CDP info will be encapsulated in PowerShell functions. 
- Purpose: Fetch and format CDP discovery information from remote clients

### Expected Components (as developed)
1. **GUI** - Ask the user for target device IP/hostname, credentials, and options 
2. **CIM-Query** - Get Network information using CIM/WMI or direct remote client queries.
3. **CDP-Query** - Fetch CDP information using incoke-command 
4. **Processbar** - Show progress of querying remote client
5. **Error Handling** - Graceful failures for unreachable devices or invalid responses

## PowerShell Conventions for This Project

### Function Naming
- Use approved PowerShell verbs: `Get-`, `Set-`, `New-`, `Remove-`, `Test-`
- Example: `Get-CDPNeighbor`, `Test-DeviceConnectivity`

### Parameter Style
- Use `[Parameter()]` attributes for clarity
- Follow PS naming: `$ComputerName`, `$Credential`, `$Port` (not camelCase)
- Provide help comments: `# .PARAMETER ParameterName`

### Output Convention
- Return custom PSObjects for consistency: `[PSCustomObject]@{ Property = $value }`
- Use `Write-Verbose`, `Write-Warning`, `Write-Error` for messaging

## Development Workflows

### Testing
- Manual testing against test devices
- Test edge cases: unreachable hosts, malformed responses, timeout conditions
- Command pattern: `.\Get-CDPInfo.ps1

### Debugging
- Use PowerShell Code with PS extension
- Enable verbosity: Add `-Verbose` parameter to diagnose issues
- Test connection separately before implementing CDP parsing

### WPF Rules
- Use XAML for defining UI layout
- Bind UI elements to PowerShell functions for event handling
- Keep UI responsive: Use background jobs or runspaces for long operations
s
## Common Patterns in This Codebase

### Error Handling
```powershell
try {
    # Connection or query logic
} catch {
    Write-Error "Failed to connect: $_"
}
```

### Device Connectivity
- Expect network timeouts; use appropriate `-ErrorAction` settings
- Consider credential management (do NOT hardcode passwords)
- Credentials will be entered by the user through the GUI

## Integration Points
- No external APIs currently;
  
## Project Maintenance Notes
- Keep the script modular: consider functions for connection, parsing, output
- Document parameter defaults and validation constraints
- Consider backward compatibility if adding optional features
