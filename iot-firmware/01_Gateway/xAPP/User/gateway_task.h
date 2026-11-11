#ifndef _GATEWAY_TASK_H_
#define _GATEWAY_TASK_H_

/**
  * @file    gateway_task.h
  * @brief   网关业务任务层对外接口声明
  * @detail  提供网关初始化、周期轮询处理函数
  *          负责ESP8266联网、MQTT上下行、LoRa与云端数据透传
  */

// 引入布尔类型定义
#include <stdbool.h>

/**
 * @brief  网关整体任务初始化
 * @param  无
 * @retval true  初始化全部成功
 *         false 初始化任意环节失败
 * @note   包含ESP8266初始化、WiFi连接、MQTT连接、订阅控制主题
 */
bool gateway_task_init(void);

/**
 * @brief  网关周期轮询任务函数
 * @param  无
 * @retval 无
 * @note   需在主循环中周期性调用
 *         处理MQTT下行控制指令、转发LoRa控制帧、定时上报心跳在线状态
 */
void gateway_task_poll(void);

void gateway_on_actuator_heartbeat(void);

#endif


