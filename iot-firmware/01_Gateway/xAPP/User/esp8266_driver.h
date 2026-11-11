/**
  * @file    esp8266_driver.h
  * @brief   ESP8266 WiFi+MQTT 驱动头文件
  * @detail  包含WiFi账号、MQTT服务器、主题配置宏定义
  *          提供ESP8266初始化、联网、MQTT连接/发布/订阅/消息检测接口
  */
#ifndef _ESP8266_DRIVER_H_
#define _ESP8266_DRIVER_H_

// 标准整型与布尔类型支持
#include <stdint.h>
#include <stdbool.h>

/**
 * @brief  WiFi 热点配置宏
 * @note   需要修改为自己实际的路由器WiFi名称和密码
 */
/* WiFi 配置（修改为实际路由器信息）*/
#define WIFI_SSID     "YOUR_WIFI_SSID"       // WiFi热点名称
#define WIFI_PASSWORD "YOUR_WIFI_PASSWORD"  // WiFi热点密码

/**
 * @brief  ESP8266复位脚
 * @note   按实际使用配置，低电平复位
 */
#define ESP_RST_PORT    GPIOB
#define ESP_RST_PIN     GPIO_PIN_15

/**
 * @brief  MQTT 服务器基础配置宏
 * @note   默认使用EMQX公共MQTT服务器，可自行更换私有服务器
 */
/* MQTT 配置（EMQX 公共服务器）*/
#define MQTT_BROKER   "124.222.110.29"  // MQTT服务器域名/IP
#define MQTT_PORT     1883              // MQTT默认端口号
#define MQTT_CLIENT_ID "stm32_gateway"  // MQTT客户端唯一标识
#define MQTT_USER     "YOUR_MQTT_USERNAME"                // MQTT登录用户名（无则留空）
#define MQTT_PASSWORD "YOUR_MQTT_PASSWORD"                // MQTT登录密码（无则留空）

/**
 * @brief  MQTT 业务主题配置
 * @note   SUB：网关订阅云端控制主题
 *         PUB：网关上报传感器数据主题
 */
/* 订阅主题（云端下发控制指令）*/
#define MQTT_SUB_TOPIC   "gateway/control"
/* 发布主题（本地上传传感器数据）*/
#define MQTT_PUB_TOPIC   "gateway/sensor"

/**
 * @brief  ESP8266模块底层初始化
 * @retval true 初始化成功  false 初始化失败
 * @note   AT检测、关闭回显、设置工作模式
 */
bool esp8266_init(void);

/**
 * @brief  ESP8266硬件复位函数
 * @note   拉低复位引脚重启模块，复位后清空串口FIFO乱码缓存
 */
void esp8266_hardware_reset(void);

/**
 * @brief  ESP8266连接指定WiFi路由器
 * @retval true 联网成功  false 联网失败
 */
bool esp8266_connect_wifi(void);

/**
 * @brief  连接MQTT服务器
 * @retval true 连接成功  false 连接失败
 * @note   配置MQTT参数并建立服务器连接
 */
bool esp8266_mqtt_connect(void);

/**
 * @brief  MQTT 向指定主题发布消息
 * @param  topic    发布主题字符串
 * @param  payload  消息载荷内容
 * @param  qos      MQTT服务质量等级 0/1/2
 * @retval true 发布成功  false 发布失败
 */
bool esp8266_mqtt_publish(const char *topic, const char *payload, int qos);

/**
 * @brief  MQTT 订阅指定主题
 * @param  topic  待订阅的主题字符串
 * @param  qos    订阅服务质量等级
 * @retval true 订阅成功  false 订阅失败
 */
bool esp8266_mqtt_subscribe(const char *topic, int qos);

/**
 * @brief  非阻塞检测并解析MQTT订阅下行消息
 * @param  topic_buf    存放解析出的主题缓存
 * @param  payload_buf  存放解析出的消息载荷缓存
 * @param  buf_size     缓冲区最大长度，防止溢出
 * @retval true 收到并解析到新消息  false 无新消息
 */
bool esp8266_mqtt_check_message(char *topic_buf, char *payload_buf, uint16_t buf_size);

bool esp8266_is_mqtt_connected(void);
void esp8266_soft_reset(void);

#endif

