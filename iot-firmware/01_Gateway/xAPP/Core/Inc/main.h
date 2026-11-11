/* USER CODE BEGIN Header */
/**
  ******************************************************************************
  * @file           : main.h
  * @brief          : Header for main.c file.
  *                   This file contains the common defines of the application.
  ******************************************************************************
  * @attention
  *
  * Copyright (c) 2026 STMicroelectronics.
  * All rights reserved.
  *
  * This software is licensed under terms that can be found in the LICENSE file
  * in the root directory of this software component.
  * If no LICENSE file comes with this software, it is provided AS-IS.
  *
  ******************************************************************************
  */
/* USER CODE END Header */

/* Define to prevent recursive inclusion -------------------------------------*/
#ifndef __MAIN_H
#define __MAIN_H

#ifdef __cplusplus
extern "C" {
#endif

/* Includes ------------------------------------------------------------------*/
#include "stm32f1xx_hal.h"

/* Private includes ----------------------------------------------------------*/
/* USER CODE BEGIN Includes */

/* USER CODE END Includes */

/* Exported types ------------------------------------------------------------*/
/* USER CODE BEGIN ET */

/* USER CODE END ET */

/* Exported constants --------------------------------------------------------*/
/* USER CODE BEGIN EC */

/* USER CODE END EC */

/* Exported macro ------------------------------------------------------------*/
/* USER CODE BEGIN EM */

/* USER CODE END EM */

/* Exported functions prototypes ---------------------------------------------*/
void Error_Handler(void);

/* USER CODE BEGIN EFP */

/* USER CODE END EFP */

/* Private defines -----------------------------------------------------------*/
#define SYS_LED_Pin GPIO_PIN_13
#define SYS_LED_GPIO_Port GPIOC
#define LORA_AUX_Pin GPIO_PIN_0
#define LORA_AUX_GPIO_Port GPIOA
#define SLAVE2_RAD_Pin GPIO_PIN_0
#define SLAVE2_RAD_GPIO_Port GPIOB
#define SLAVE2_GREEN_Pin GPIO_PIN_1
#define SLAVE2_GREEN_GPIO_Port GPIOB
#define NET_GREEN_Pin GPIO_PIN_13
#define NET_GREEN_GPIO_Port GPIOB
#define NET_RAD_Pin GPIO_PIN_14
#define NET_RAD_GPIO_Port GPIOB
#define SLAVE1_RAD_Pin GPIO_PIN_15
#define SLAVE1_RAD_GPIO_Port GPIOB
#define SLAVE1_GREEN_Pin GPIO_PIN_8
#define SLAVE1_GREEN_GPIO_Port GPIOA
#define LORA_MOD0_Pin GPIO_PIN_11
#define LORA_MOD0_GPIO_Port GPIOA
#define LORA_MOD1_Pin GPIO_PIN_12
#define LORA_MOD1_GPIO_Port GPIOA
#define BEEP_PORT_Pin GPIO_PIN_5
#define BEEP_PORT_GPIO_Port GPIOB

/* USER CODE BEGIN Private defines */

/* USER CODE END Private defines */

#ifdef __cplusplus
}
#endif

#endif /* __MAIN_H */
