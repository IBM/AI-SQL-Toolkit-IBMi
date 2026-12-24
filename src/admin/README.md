# AI-SQL-Toolkit-IBMi Configuration Administration Application

## Overview

This is a 5250 green-screen application for administering the AISQLTKT configuration system. It provides a menu-driven interface for managing user configurations across multiple AI and integration services including WatsonX, Ollama, OpenAI-compatible endpoints, Kafka, Slack, and Twilio.

## Features

- **User Management**: Add, modify, delete, and list users in the configuration system
- **Service Configuration**: Configure settings for AI and integration services
- **Administrator-Only Access**: Secure access with `*OWNER` authority to bypass RCAC
- **Menu-Driven Interface**: Easy navigation through intuitive 5250 screens
- **Field Validation**: Input validation and error handling
- **Database Integration**: Direct updates to `AISQLTKT.CONF` table
- **Secure by Default**: `make admin` explicitly applies `*PUBLIC *EXCLUDE` object authorities

## Prerequisites

### System Requirements

- IBM i operating system (V7R3 or later recommended)
- `AISQLTKT` schema/library must exist
- `AISQLTKT.CONF` table must be created (run root `make` first)
- Authority to create objects in the `AISQLTKT` library

### User Requirements

- The administrator running this application must have authority to the `AISQLTKT` library and `AISQLTKT.CONF` table.
- When Row and Column Access Control (RCAC) is active on `AISQLTKT.CONF`, programs compile with `USRPRF(*OWNER)` to allow authorized administrators to manage configurations across user profiles.

## Installation & Build

### 1. Build via Root Makefile (Recommended)

From the root project directory:

```bash
# Build the core toolkit
make

# Build and secure the 5250 admin green screen application
make admin
```

### 2. Standalone Build

You can also build directly from `src/admin`:

```bash
cd src/admin
make all
```

Or with verbose output:

```bash
make all VERBOSE=1
```

### Build Options

- `make all` - Build SQL procedures, display files, RPGLE programs, and apply authority lockdown (default)
- `make sql` - Build SQL procedures only
- `make dspf` - Build display files only
- `make rpgle` - Build RPGLE programs only
- `make secure` - Apply `*PUBLIC *EXCLUDE` authority on all `CFG*` objects
- `make clean` - Remove compiled objects from the target library
- `make help` - Show available targets and options

## Usage

### Starting the Application

From a 5250 emulator session:

```cl
ADDLIBLE LIB(AISQLTKT)
CALL PGM(AISQLTKT/CFGMENU)
```

### Main Menu

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│                    AISQLTKT Configuration Administration                    │
│                                                                             │
│  Select an option:                                                          │
│                                                                             │
│    1. User Management                                                       │
│    2. WatsonX Configuration                                                 │
│    3. Ollama Configuration                                                  │
│    4. OpenAI Compatible Configuration                                       │
│    5. Kafka Configuration                                                   │
│    6. Slack Configuration                                                   │
│    7. Twilio Configuration                                                  │
│                                                                             │
│   90. Exit                                                                  │
│                                                                             │
│  Selection: __                                                              │
│                                                                             │
│  F3=Exit                                                                    │
└─────────────────────────────────────────────────────────────────────────────┘
```

### User Management (Option 1)

Option 1 provides user management actions:
- **Action 1 (Add)**: Create a new user configuration entry
- **Action 2 (Change)**: Modify existing user configuration
- **Action 4 (Delete)**: Remove a user from the configuration system
- **Action 5 (Display)**: View user status (read-only)
- **Action 9 (List)**: List up to 10 configured users

### Service Configuration (Options 2–7)

Options 2–7 allow you to configure specific services for a selected user:
1. Enter the target user profile name and press **Enter** to load existing settings.
2. Edit or fill in the configuration fields.
3. Press **Enter** to save changes to `AISQLTKT.CONF`.
4. Press **F12** or **F3** to cancel / return to the previous menu.

### Configuration Fields

- **WatsonX (Option 2)**: Region, API Version, API Key (masked), Project ID
- **Ollama (Option 3)**: Protocol (http/https), Server, Port, Model
- **OpenAI Compatible (Option 4)**: Protocol (http/https), Server, Port, Model, API Key (masked), Base Path
- **Kafka (Option 5)**: Protocol (http/https), Broker, Port, Topic
- **Slack (Option 6)**: Webhook URL (masked)
- **Twilio (Option 7)**: Phone Number, Account SID, Auth Token (masked)

### Function Keys

- **F3**: Exit / return to caller
- **F12**: Cancel and return to menu

## Security & Access Control

- **Ownership & Adoption**: Programs are created with `USRPRF(*OWNER)` to allow administrative maintenance under RCAC rules.
- **Authority Hardening**: The build target `make secure` explicitly revokes public authority (`*PUBLIC *EXCLUDE`) on all `CFG*` programs and display files.
- **Granting Admin Access**: To grant a specific user or group administrative access:
  ```cl
  GRTOBJAUT OBJ(AISQLTKT/CFG*) OBJTYPE(*PGM) USER(ADMINUSER) AUT(*USE)
  GRTOBJAUT OBJ(AISQLTKT/CFG*) OBJTYPE(*FILE) USER(ADMINUSER) AUT(*USE)
  ```
- **Password Masking**: Sensitive fields (API keys, secrets, tokens) use `DSPATR(ND)` / `CHECK(LC)` on 5250 screens so input is not echoed.

## File Structure

```text
src/admin/
├── README.md                 # This file
├── Makefile                  # Build automation
│
├── dspf/                     # 5250 DDS Display file sources
│   ├── CFGMENUD.dspf         # Main menu
│   ├── CFGUSERD.dspf         # User management
│   ├── CFGWXD.dspf           # WatsonX config
│   ├── CFGOLLAMD.dspf        # Ollama config
│   ├── CFGOPENAID.dspf       # OpenAI config
│   ├── CFGKAFKAD.dspf        # Kafka config
│   ├── CFGSLACKD.dspf        # Slack config
│   └── CFGTWILIOD.dspf       # Twilio config
│
├── rpgle/                    # Free-form ILE RPG programs with embedded SQL
│   ├── CFGMENU.rpgle         # Main menu controller
│   ├── CFGUSER.rpgle         # User management controller
│   ├── CFGWX.rpgle           # WatsonX config controller
│   ├── CFGOLLAMA.rpgle       # Ollama config controller
│   ├── CFGOPENAI.rpgle       # OpenAI config controller
│   ├── CFGKAFKA.rpgle        # Kafka config controller
│   ├── CFGSLACK.rpgle        # Slack config controller
│   └── CFGTWILIO.rpgle       # Twilio config controller
│
└── sql/                      # Administrative SQL stored procedures
    ├── conf_get_user.sql     # Get user configuration
    ├── conf_list_users.sql   # List users
    ├── conf_update_watsonx.sql
    ├── conf_update_ollama.sql
    ├── conf_update_openai.sql
    ├── conf_update_kafka.sql
    ├── conf_update_slack.sql
    └── conf_update_twilio.sql
```
