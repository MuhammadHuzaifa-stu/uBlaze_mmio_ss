# MicroBlaze SoC Software

## 1. Overview

The software is organized using a layered Hardware Abstraction Layer (HAL) approach. This separates application logic from hardware-specific register access and makes individual peripheral drivers reusable across applications.

The software is written in C++ and targets the MicroBlaze processor in the Artix-7-based SoC.

## 2. Software Architecture

The software is divided into three main parts:

- **Applications (`apps/`)** – Application entry points and high-level system functionality.
- **Drivers (`drivers/`)** – Peripheral-specific drivers that provide an interface for interacting with hardware IPs.
- **Platform (`platform/`)** – Common system initialization, hardware address mapping, and low-level memory-mapped I/O access.

### 2.1 Applications

The `apps/` directory contains the application entry points.

- `vanilla_test/main_vanilla_test.cpp` – Application for testing the standard peripheral functionality.
- `video_test/main_video_test.cpp` – Application for testing the video subsystem.

Only one application entry point is selected for a software build.

### 2.2 Drivers

The `drivers/` directory contains the peripheral drivers. Each driver has its own `include/` and `src/` directories.

| Driver | Responsibility |
|---|---|
| GPIO | General-purpose input/output |
| Timer | Timer peripheral access |
| UART | Serial communication |
| SPI | Serial Peripheral Interface |
| I2C | Inter-Integrated Circuit communication |
| Video | VGA/video output functionality |

Each driver provides a header file containing its interface and a source file containing its implementation.

### 2.3 Platform

The `platform/` directory contains common functionality shared by the applications and drivers.

| File | Responsibility |
|---|---|
| `chu_init.h` | Declares common system initialization functionality. |
| `chu_init.cpp` | Implements system initialization. |
| `chu_io_map.h` | Defines the memory-mapped peripheral addresses and hardware slot mapping. |
| `chu_io_rw.h` | Provides low-level memory-mapped I/O read/write operations. |

## 3. Directory Structure

```text
software/
├── apps/
│   ├── vanilla_test/
│   │   └── main_vanilla_test.cpp
│   └── video_test/
│       └── main_video_test.cpp
│
├── drivers/
│   ├── gpio/
│   │   ├── include/gpio_core.h
│   │   └── src/gpio_core.cpp
│   ├── timer/
│   │   ├── include/timer_core.h
│   │   └── src/timer_core.cpp
│   ├── uart/
│   │   ├── include/uart_core.h
│   │   └── src/uart_core.cpp
│   ├── spi/
│   │   ├── include/spi_core.h
│   │   └── src/spi_core.cpp
│   ├── i2c/
│   │   ├── include/i2c_core.h
│   │   └── src/i2c_core.cpp
│   └── video/
│       ├── include/vga_core.h
│       └── src/vga_core.cpp
│
└── platform/
    ├── include/
    │   ├── chu_init.h
    │   ├── chu_io_map.h
    │   └── chu_io_rw.h
    └── src/
        └── chu_init.cpp
```

## 4. Building the Software

Software builds are managed through the repository's root `Makefile`.

The default application is `main_vanilla_test.cpp`. To build the video application instead, specify:

```bash
make software SW_MAIN=main_video_test.cpp
```

The build process stages the selected application, driver source files, and platform source files, configures the Vitis application, and generates the MicroBlaze ELF executable.

The generated ELF is located at:

```text
vitis_ws/mmio_ss_test/Debug/mmio_ss_test.elf
```

Refer to the repository root `README.md` for the complete build workflow and available Makefile targets.