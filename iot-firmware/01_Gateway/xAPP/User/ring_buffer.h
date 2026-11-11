/**
  * @file    ring_buffer.h
  * @brief   通用环形缓冲区（支持多实例）
  */
#ifndef _RING_BUFFER_H_
#define _RING_BUFFER_H_

#include <stdint.h>
#include <stdbool.h>

/* 环形缓冲区结构体（外部可定义多个实例）*/
typedef struct {
	volatile uint32_t in;      // 写指针（生产）
	volatile uint32_t out;     // 读指针（消费）
	uint8_t *buffer;           // 缓冲区数组指针
	uint32_t size;             // 缓冲区大小（必须是2的幂）
} ring_buffer_t;

/**
  * @brief 初始化环形缓冲区
  * @param rb   结构体指针
  * @param buf  外部提供的字节数组
  * @param size 数组大小（必须是2的幂次方，如 256、512）
  */
void ring_buffer_init(ring_buffer_t *rb, uint8_t *buf, uint32_t size);

/**
  * @brief 向环形缓冲区写入一个字节
  * @param rb   结构体指针
  * @param data 要写入的字节
  * @retval true  写入成功
  * @retval false 缓冲区已满，数据丢失
  */
bool ring_buffer_write(ring_buffer_t *rb, uint8_t data);

/**
  * @brief 从环形缓冲区读取一个字节
  * @param rb   结构体指针
  * @param data 存储读取字节的指针
  * @retval true  读取成功，data有效
  * @retval false 缓冲区为空
  */
bool ring_buffer_read(ring_buffer_t *rb, uint8_t *data);

/**
  * @brief 获取环形缓冲区中可读字节数
  * @param rb 结构体指针
  * @retval 待读字节数
  */
uint32_t ring_buffer_available(ring_buffer_t *rb);

/**
  * @brief 清空环形缓冲区（重置读写指针）
  * @param rb 结构体指针
  */
void ring_buffer_reset(ring_buffer_t *rb);

#endif
