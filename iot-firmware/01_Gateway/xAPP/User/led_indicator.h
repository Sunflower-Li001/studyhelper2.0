#ifndef _LED_INDICATOR_H_
#define _LED_INDICATOR_H_

#include <stdint.h>
#include <stdbool.h>

// 定义三种指示灯类型
typedef enum {
	LED_SENSOR_NODE,   // 采集节点状态
	LED_ACTUATOR_NODE, // 执行节点状态
	LED_NETWORK        // 网络状态
} led_type_t;

// 初始化所有 LED 引脚
void led_init(void);

// 设置指示灯颜色：true=绿色，false=红色；若同时关闭可提供 off 函数
void led_set_color(led_type_t type, bool green);

// 便捷函数：设置绿色
static inline void led_set_green(led_type_t type)
{
	led_set_color(type, true);
}
// 便捷函数：设置红色
static inline void led_set_red(led_type_t type)
{
	led_set_color(type, false);
}

#endif

