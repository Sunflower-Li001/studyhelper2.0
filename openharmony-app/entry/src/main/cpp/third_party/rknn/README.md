# RKNN C API header

Public RKNN-Toolkit2 **v2.3.2** header from Rockchip:

- [Original header](https://github.com/airockchip/rknn-toolkit2/blob/v2.3.2/rknpu2/runtime/Linux/librknn_api/include/rknn_api.h)
- [SDK repository](https://github.com/airockchip/rknn-toolkit2/tree/v2.3.2)
- SHA-256: `c48e11a6f41b451a5fd1e4ad774ea60252d3d94f78bee9b21ea3d21b21deba9a`

The header's original copyright notice is preserved. The SDK license is included in `LICENSE`; it is separate from this project's own source license. No Rockchip runtime binary is included. The actual SC3568HA system needs a vendor-supported `librknnrt.so`, matching driver, OS C library and ABI. A Linux/glibc runtime cannot be assumed to load on OpenHarmony/musl.

`ai/native_tests/fake_rknn.cpp` is a team-written CPU test fixture, never a replacement for the vendor runtime and never packaged in the HAP.
