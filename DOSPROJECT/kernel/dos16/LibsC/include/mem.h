#ifndef MEM_H
#define MEM_H

#include <stddef.h>

void* malloc(size_t size);
void* calloc(size_t count, size_t size);
void  free(void* ptr);

#endif