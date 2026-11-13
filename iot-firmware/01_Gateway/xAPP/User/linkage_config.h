#ifndef YUNLIAN_LINKAGE_CONFIG_H
#define YUNLIAN_LINKAGE_CONFIG_H

#define LIGHT_ON_LUX             1000u
#define LIGHT_OFF_LUX            1400u
#define FAN_TEMP_ON_X10           300
#define FAN_TEMP_OFF_X10          280
#define FAN_HUMI_ON_X10           800u
#define FAN_HUMI_OFF_X10          750u
/* AIR humidity demonstration only; not a soil-water measurement. */
#define PUMP_AIR_DEMO_ENABLE      0
#define PUMP_HUMI_ON_X10          400u
#define PUMP_HUMI_OFF_X10         550u
#define PUMP_MAX_RUN_MS           30000u
#define MANUAL_HOLD_MS            60000u
#define LINK_TIMEOUT_MS           15000u
#define SENSOR_TIMEOUT_MS         15000u
#define STATE_REPORT_MS           5000u
#define CONTROL_RETRY_MS          3000u

#define CONTROL_MANUAL            0u
#define CONTROL_AUTO              1u
#define CONTROL_REARM             2u
#endif
