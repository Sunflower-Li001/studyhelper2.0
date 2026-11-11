#include "led_indicator.h"
#include "main.h"

/**
 * @brief  LED 硬件引脚定义
 * @note   可根据实际硬件电路修改端口与引脚
 */
// 传感器节点 红绿LED引脚
#define SENSOR_RED_PORT     GPIOA
#define SENSOR_RED_PIN      GPIO_PIN_8
#define SENSOR_GREEN_PORT   GPIOB
#define SENSOR_GREEN_PIN    GPIO_PIN_15

// 执行器节点 红绿LED引脚
#define ACTUATOR_RED_PORT   GPIOB
#define ACTUATOR_RED_PIN    GPIO_PIN_1
#define ACTUATOR_GREEN_PORT GPIOB
#define ACTUATOR_GREEN_PIN  GPIO_PIN_0

// 网络状态 红绿LED引脚
#define NET_RED_PORT        GPIOB
#define NET_RED_PIN         GPIO_PIN_14
#define NET_GREEN_PORT      GPIOB
#define NET_GREEN_PIN       GPIO_PIN_13

/**
 * @brief  LED 亮灭电平定义
 * @note   高电平点亮，低电平熄灭；硬件极性相反可直接修改宏
 */
// 点亮电平（根据硬件：高电平亮）
#define LED_ON   GPIO_PIN_SET
#define LED_OFF  GPIO_PIN_RESET

/**
 * @brief  内部辅助函数：单独设置一个GPIO引脚高低电平
 * @param  port : GPIO端口基地址
 * @param  pin  : GPIO引脚号
 * @param  state: 电平状态 LED_ON / LED_OFF
 * @retval 无
 */
// 内部辅助：设置单个 LED 引脚状态
static void set_pin(GPIO_TypeDef *port, uint16_t pin, uint8_t state)
{
	HAL_GPIO_WritePin(port, pin, state);
}

/**
 * @brief  所有状态LED引脚初始化
 * @param  无
 * @retval 无
 * @note   配置为推挽输出、低速模式
 *         初始化默认设置各LED初始颜色状态
 */
void led_init(void)
{
	// 定义GPIO初始化配置结构体
	GPIO_InitTypeDef gpio = {0};
	// 设置GPIO为通用推挽输出模式
	gpio.Mode = GPIO_MODE_OUTPUT_PP;
	// 设置GPIO速度为低速
	gpio.Speed = GPIO_SPEED_FREQ_LOW;

	// 初始化采集节点 红色LED引脚
	gpio.Pin = SENSOR_RED_PIN;
	HAL_GPIO_Init(SENSOR_RED_PORT, &gpio);
	// 初始化采集节点 绿色LED引脚
	gpio.Pin = SENSOR_GREEN_PIN;
	HAL_GPIO_Init(SENSOR_GREEN_PORT, &gpio);

	// 初始化执行节点 红色LED引脚
	gpio.Pin = ACTUATOR_RED_PIN;
	HAL_GPIO_Init(ACTUATOR_RED_PORT, &gpio);
	// 初始化执行节点 绿色LED引脚
	gpio.Pin = ACTUATOR_GREEN_PIN;
	HAL_GPIO_Init(ACTUATOR_GREEN_PORT, &gpio);

	// 初始化网络状态 红色LED引脚
	gpio.Pin = NET_RED_PIN;
	HAL_GPIO_Init(NET_RED_PORT, &gpio);
	// 初始化网络状态 绿色LED引脚
	gpio.Pin = NET_GREEN_PIN;
	HAL_GPIO_Init(NET_GREEN_PORT, &gpio);

	// 上电初始化：传感器节点默认红灯亮
	led_set_color(LED_SENSOR_NODE, false);
	// 上电初始化：执行器节点默认红灯亮
	led_set_color(LED_ACTUATOR_NODE, false);
	// 上电初始化：网络状态默认绿灯灭、红灯亮
	led_set_color(LED_NETWORK, false);
}

/**
 * @brief  设置指定类型LED显示红色或绿色
 * @param  type   : LED类型 传感器节点/执行器节点/网络状态
 * @param  green  : true=亮绿灯灭红灯  false=亮红灯灭绿灯
 * @retval 无
 */
void led_set_color(led_type_t type, bool green)
{
	// 定义红绿LED对应的端口变量
	GPIO_TypeDef *red_port, *green_port;
	// 定义红绿LED对应的引脚变量
	uint16_t red_pin, green_pin;

	// 根据LED类型匹配对应的红绿引脚
	switch (type) {
	// 传感器节点LED
	case LED_SENSOR_NODE:
		red_port = SENSOR_RED_PORT;
		red_pin = SENSOR_RED_PIN;
		green_port = SENSOR_GREEN_PORT;
		green_pin = SENSOR_GREEN_PIN;
		break;

	// 执行器节点LED
	case LED_ACTUATOR_NODE:
		red_port = ACTUATOR_RED_PORT;
		red_pin = ACTUATOR_RED_PIN;
		green_port = ACTUATOR_GREEN_PORT;
		green_pin = ACTUATOR_GREEN_PIN;
		break;

	// 网络状态指示灯LED
	case LED_NETWORK:
		red_port = NET_RED_PORT;
		red_pin = NET_RED_PIN;
		green_port = NET_GREEN_PORT;
		green_pin = NET_GREEN_PIN;
		break;

	default:
		// 非法LED类型，直接退出不做处理
		return;
	}

	// 控制逻辑：绿色亮起、红色熄灭
	if (green) {
		set_pin(green_port, green_pin, LED_ON);
		set_pin(red_port, red_pin, LED_OFF);
	}
	// 控制逻辑：红色亮起、绿色熄灭
	else {
		set_pin(red_port, red_pin, LED_ON);
		set_pin(green_port, green_pin, LED_OFF);
	}
}
