[README.md](https://github.com/user-attachments/files/36671119/README.md)
# RescueYourPC

A Windows .bat/PowerShell tool that helps fight TJprojMain (Mofksys) and points out suspicious processes. The menu is available in Brazilian Portuguese and English.

## Features
- Removes known TJprojMain processes, scheduled tasks and startup entries
- Looks for the TJprojMain marker in .exe files
- Flags suspicious processes and lets you quarantine them
- Security shortcuts (firewall, Defender, Windows repair) and performance tweaks

## How to use
Download `RescueYourPC.bat`, read the code, then run it. It asks for administrator rights and then for your language.

## Warnings
- **This is not an antivirus.** Detection relies on simple rules and can produce false positives and false negatives.
- It **does not disinfect** infected .exe files.
- Still being tested. Use at your own risk and back up your data first.
- Do not publish `suspects.txt`: it may contain your user name.
