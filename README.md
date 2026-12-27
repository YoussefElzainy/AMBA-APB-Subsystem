# AMBA APB4 Subsystem

An APB4 master communicating with two memory-mapped slaves, written in Verilog HDL.

## Overview Diagram

![AMBA APB4 Subsystem overview diagram](docs/overview.png)

## Architecture

| Module | Role |
|---|---|
| `apb_master_controller` | IDLE, SETUP and ACCESS state machine with a request/response interface |
| `apb_address_decoder` | Generates the slave selects from `paddr` |
| `apb_slave_controller` | 4096 x 32-bit memory with byte strobes; no wait states |
| `apb_subsystem_top` | Connects the blocks and multiplexes the slave responses |

## Address Map

| Range | Target |
|---|---|
| `0x0000_0000` to `0x0000_3FFF` | Slave 1 |
| `0x0000_4000` to `0x0000_7FFF` | Slave 2 |
| Other addresses | `PSLVERR` |

## Verification

- `APB Master/APB_Master_Controller_tb.v`: self-checking testbench with wait states, byte strobes, error responses, back-to-back transfers, random traffic and protocol checks.
- `Tiop Module/APB_Top_tb.v`: self-checking system test of both slaves and the unmapped-address response.

With QuestaSim, `do File/run.do` expects the source files and the script in one working directory. With Icarus Verilog:

```bash
iverilog -g2012 -o apb.vvp "APB Master/APB_Master_Controller.v" "APB Slave/"*.v "Tiop Module/"*.v
vvp apb.vvp
```

Further detail is in [Documentation](Documentation/APB_Project_Documentation.pdf).
