# **FSLogix on Azure: Break and Fix Practice Lab**

A small Azure lab for practicing FSLogix troubleshooting. A script builds two VMs, then breaks something at random. My job is to find out what's wrong, fix it, and prove it worked.

> **🚧 Project status (Planned):** The scripts are written but haven't been run yet. The **My result** lines are blank until I do.

---

## 📜 Introduction

On shared virtual desktops, people may land on a different machine each time they sign in. FSLogix keeps each person's Windows profile in a virtual disk on a file share and attaches it at sign-in, so their files and settings follow them.

When it can't attach, the person may see an empty desktop. The cause could be the share, the network, or a setting, and they can all look the same to the user. This lab is for practicing how to tell them apart.

### Objectives
- [ ] See a healthy FSLogix profile attach.
- [ ] Break it one way and find the evidence.
- [ ] Solve three mystery problems without looking at the answer.
- [ ] Explain each one in plain words.

---

## 🏗️ Lab layout

```text
        My PC (only my IP address is allowed in)
                       │  Remote Desktop
                       ▼
┌──────────────────────────┐                    ┌──────────────────────────┐
│  DESK01                  │   SMB, port 445    │  FILE01                  │
│  Windows Server 2022     │ ─────────────────▶ │  Windows Server 2022     │
│                          │                    │                          │
│  • FSLogix               │                    │  • \\FILE01\Profiles     │
│  • labuser signs in here │ ◀───────────────── │  • labuser's VHDX        │
│                          │  profile attaches  │  • no public address     │
└──────────────────────────┘                    └──────────────────────────┘
```

| File | What it does |
|---|---|
| `Deploy-Lab.ps1` | Builds everything and shows the sign-in details |
| `Set-LabFault.ps1` | Breaks something, shows the answer, or puts it back |
| `Remove-Lab.ps1` | Deletes the lab so it stops costing money |
| `main.bicep` and `setup/` | The Azure template and VM setup, used by `Deploy-Lab.ps1` |

---

## 🔧 Prerequisites

- [ ] An Azure subscription I'm allowed to use for personal labs
- [ ] My public IPv4 address (search "what is my IP")
- [ ] [Azure Cloud Shell](https://shell.azure.com) set to PowerShell, or Azure CLI on my PC
- [ ] An [eligible FSLogix license](https://learn.microsoft.com/en-us/fslogix/overview-prerequisites)

> **💲 Cost:** The two VMs cost about 10 cents an hour together in East US, plus a little for disks and the public address. Prices change, so check first. Both VMs are set to shut down at 0500 UTC, but **disks still cost money until I run `Remove-Lab.ps1`**.

---

## 1️⃣ Build it

**Rationale:** One command means I can rebuild it any time and spend my time troubleshooting.

```powershell
./Deploy-Lab.ps1 -MyIp <my public IP>
```

*Expected outcome: the address of DESK01 and two passwords. Save them, because they aren't shown again.*

**My result:** _fill in_

---

## 2️⃣ See it working

**Rationale:** I need to know what "good" looks like before I break it.

1. Connect to DESK01 with Remote Desktop as `DESK01\labuser`.
2. Save a file named `test.txt` on the desktop.
3. **Sign out.** Closing the window only disconnects, and the profile stays attached.
4. Connect again and check that `test.txt` is there.

Then connect as `DESK01\labadmin`, open PowerShell as administrator, and look at a healthy sign-in:

```powershell
Get-ItemProperty HKLM:\SOFTWARE\FSLogix\Profiles | Select-Object Enabled, VHDLocations
Test-NetConnection FILE01 -Port 445 | Select-Object TcpTestSucceeded
Get-ChildItem C:\ProgramData\FSLogix\Logs\Profile | Sort-Object LastWriteTime | Select-Object -Last 1 | Get-Content -Tail 40
```

*Expected outcome: Enabled is 1, the path is `\\FILE01\Profiles`, port 445 works, and the log shows the profile loading.*

**My result:** _fill in_

📷 _Screenshot: the healthy log_

---

## 3️⃣ Break it once, knowing the answer

**Rationale:** Permissions are one of the most common FSLogix problems, so I start there.

Sign out of `labuser`, then from Cloud Shell or my PC:

```powershell
./Set-LabFault.ps1 -Fault ShareAccess
```

Sign in as `labuser` and see what the user sees. Then sign in as `labadmin` and run the same three checks from step 2.

*Expected outcome: a fresh desktop without `test.txt`. Port 445 still works, and the log says "Access is denied." The server is up, but the user isn't allowed in.*

Put it back and prove it:

```powershell
./Set-LabFault.ps1 -Fix
```

**My result:** _fill in_

📷 _Screenshots: the empty desktop, the log error, and the file back_

---

## 4️⃣ Solve a mystery

**Rationale:** Real cases don't come with the answer.

```powershell
./Set-LabFault.ps1 -Mystery
```

Treat it like a support case:

| Step | Question | Where to look |
|---|---|---|
| 1 | What does the user see? | Sign in as `labuser` |
| 2 | Is FSLogix turned on? | `Enabled` in the registry |
| 3 | Is it pointing to the right place? | `VHDLocations` in the registry |
| 4 | Can DESK01 reach the server? | `Test-NetConnection FILE01 -Port 445` |
| 5 | Is the user allowed in? | FSLogix log, and share permissions on FILE01 |

Write down the answer **before** checking it:

```powershell
./Set-LabFault.ps1 -Reveal
./Set-LabFault.ps1 -Fix
```

To look at FILE01, connect to it with Remote Desktop **from DESK01** as `FILE01\labadmin`. Then run `Get-SmbShareAccess -Name Profiles`.

<details>
  <summary><strong>🔑 Clues for each problem (try it first)</strong></summary>

| Problem | What gives it away |
|---|---|
| FSLogix is off | `Enabled` is 0, and there's no new load attempt in the log |
| Wrong path | Port 445 works, but `VHDLocations` doesn't match the real share name |
| Port 445 blocked | The connection test fails |
| No share access | Settings and network are fine, but the log says access is denied |

</details>

| Mystery | What I saw | What I checked | My answer | Right? |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |

---

## 5️⃣ Clean up

```powershell
./Remove-Lab.ps1
```

*Expected outcome: "The lab is gone."* Check the Azure portal to be sure.

To pause without deleting, use `az vm deallocate -g rg-fslogix-lab -n DESK01` and the same for FILE01. Disks and the public address still cost money.

**My result:** _fill in_

---

## 🗣️ Say it out loud

Explain each one in under a minute:

1. What is FSLogix, and what problem does it solve?
2. A user signs in to an empty desktop. What do you check, and in what order?
3. The server is reachable, but the profile won't load. What does that tell you?
4. Forty users have the same problem. How does that change where you look?
5. How do you prove it's fixed?

---

## 🧠 What I learned

- **What surprised me:** _fill in_
- **What I'd check first next time:** _fill in_
- **What I'd change in this lab:** _fill in_

---

## 📎 References

- [Configure profile containers](https://learn.microsoft.com/en-us/fslogix/how-to-configure-profile-containers)
- [Troubleshoot old, temporary, or local profiles](https://learn.microsoft.com/en-us/fslogix/troubleshooting-old-temp-local-profiles)
- [FSLogix logs and diagnostics](https://learn.microsoft.com/en-us/fslogix/troubleshooting-events-logs-diagnostics)
- [Include and exclude groups](https://learn.microsoft.com/en-us/fslogix/concepts-include-exclude-groups)

> This lab uses simple settings for one test user. For real use, follow Microsoft's [recommended storage permissions](https://learn.microsoft.com/en-us/fslogix/how-to-configure-storage-permissions).
