# AI-SQL-Toolkit-IBMi

SQL tools for AI on IBM i.

## Documentation

Please see the full documentation [here](https://ibm.github.io/AI-SQL-Toolkit-IBMi/).

## Building the Toolkit

### Core Toolkit (SQL Services)

To build the core SQL toolkit and register all procedures, functions, and variables into the target schema (defaults to `aisqltkt`):

```bash
make
```

To run the automated test suite:

```bash
make test
```

### 5250 Configuration Administration Tool (Optional)

An interactive 5250 green-screen administration tool is provided in `src/admin` for managing credentials and endpoints (WatsonX, Ollama, OpenAI-compatible, Kafka, Slack, Twilio, and User Management).

To build and secure the 5250 admin programs and display files (requires ILE RPG and DDS compilers):

```bash
make admin
```

To run the administration application from a 5250 emulator session:

```cl
ADDLIBLE LIB(AISQLTKT)
CALL PGM(AISQLTKT/CFGMENU)
```

See [src/admin/README.md](src/admin/README.md) for details on architecture, screens, and access control.
