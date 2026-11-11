/**
  * @file    control.h
  * @brief   Ӳ�����ƣ����ȡ�ˮ�á�LED���ʹ�������ȡ
  * @details ��������GPIO���š���Ч���Ƶ�ƽ������Ӳ�������봫�������ݶ�ȡ�ӿ�
  */
#ifndef _CONTROL_H_
#define _CONTROL_H_

// ��׼�������Ͷ���
#include <stdint.h>
// STM32 HAL��������塢GPIO�˿������ź궨��
#include "main.h"

/**
 * @brief ��������GPIO����
 * @note �������޸Ķ˿ڡ����š��ߵ���Ч��ƽ
 */
#define FAN_GPIO_PORT      GPIOC
#define FAN_GPIO_PIN       GPIO_PIN_13
#define FAN_ON_LEVEL       GPIO_PIN_RESET   /* �͵�ƽ���� */
#define FAN_OFF_LEVEL      GPIO_PIN_SET

/**
 * @brief ˮ������GPIO����
 * @note �ߵ�ƽΪ�������͵�ƽΪ�ر�
 */
#define PUMP_GPIO_PORT     GPIOC
#define PUMP_GPIO_PIN      GPIO_PIN_14
#define PUMP_ON_LEVEL      GPIO_PIN_SET
#define PUMP_OFF_LEVEL     GPIO_PIN_RESET

/**
 * @brief LED����GPIO����
 * @note �ߵ�ƽ�������͵�ƽϨ��
 */
#define LED_GPIO_PORT      GPIOA
#define LED_GPIO_PIN       GPIO_PIN_0
#define LED_ON_LEVEL       GPIO_PIN_SET
#define LED_OFF_LEVEL      GPIO_PIN_RESET

/**
 * @brief ��Դ������GPIO����
 * @note �ߵ�ƽ���У��͵�ƽ�ر�
 */
#define BEEP_GPIO_PORT      GPIOB
#define BEEP_GPIO_PIN       GPIO_PIN_5
#define BEEP_ON_LEVEL       GPIO_PIN_SET
#define BEEP_OFF_LEVEL      GPIO_PIN_RESET

/**
 * @brief ���ȿ��ؿ��ƺ���
 * @param on ����״̬��1�������ȣ�0�رշ���
 */
void control_fan(uint8_t on);

/**
 * @brief ˮ�ÿ��ؿ��ƺ���
 * @param on ����״̬��1����ˮ�ã�0�ر�ˮ��
 */
void control_pump(uint8_t on);

/**
 * @brief ���������ؿ��ƺ���
 * @param on ����״̬��1������0�ر�
 */
void control_beep(uint8_t on);

/**
 * @brief LED�ƹ���ƺ���
 * @param on �ƿ���״̬��1������0Ϩ��
 * @param brightness ���Ȳ�����Ԥ������PWM������չʹ��
 */
void control_led(uint8_t on, uint8_t brightness);

void Sensors_Init(void);

/**
 * @brief ��ȡ������������ʪ�ȡ���������
 * @param temp  ����¶�ֵ���Ŵ�10���洢
 * @param humi  ���ʪ��ֵ���Ŵ�10���洢
 * @param light �������ǿ�ȣ���λLux
 */
uint8_t get_sensor_data(uint16_t *temp, uint16_t *humi, uint16_t *light);

#endif
