# Offline validation

From the extracted package root run:

```text
python -B -X utf8 validate.py --self-test
```

The standard-library validator checks base counts and references, then corrective predicates, migrations, schedules, event boss phase and settlement contracts, gate signals, and secret claim groups. The self-test mutates in-memory copies to confirm defective definitions are rejected. The command does not modify package contents.

`MANIFEST.sha256` covers all delivery files except itself. `VALIDATION_REPORT.txt` records exact program output. The [audit report](AUDIT_REPORT.md) records verification scope and results. See the [unresolved dependency register](UNRESOLVED_DEPENDENCIES.md) for accepted-source, Studio and runtime obligations.

The 0.4.2 validator also checks the F01–F07 register, proof and claim separation, personal settlement policies, schedule and board issuance bindings, EV14 regional approval and eight-second channels. The new self-test cases alter each amendment independently. See [the verification report](FINAL_VERIFICATION.md) for runtime acceptance cases.
