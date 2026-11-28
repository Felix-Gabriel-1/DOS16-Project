#include "mem.h"
#include <stdint.h>

#define HEAP_SIZE (16u * 1024u)
#define ALIGN4(x) (((x) + 3u) & ~3u)

typedef struct Block {
    size_t size;
    int is_free;
    struct Block* next;
} Block;

_Static_assert(sizeof(Block) % 4u == 0, "heap block header must be 4-byte aligned");

static uint8_t g_heap[HEAP_SIZE] __attribute__((aligned(4)));
static Block* g_head = NULL;

static void heap_init_once(void) {
    if (g_head != NULL) {
        return;
    }

    g_head = (Block*)g_heap;
    g_head->size = HEAP_SIZE - sizeof(Block);
    g_head->is_free = 1;
    g_head->next = NULL;
}

void* malloc(size_t size) {
    if (size == 0 || size > HEAP_SIZE - sizeof(Block)) {
        return NULL;
    }

    heap_init_once();
    size = ALIGN4(size);
    if (size > HEAP_SIZE - sizeof(Block)) {
        return NULL;
    }

    Block* curr = g_head;

    while (curr != NULL) {
        if (curr->is_free && curr->size >= size) {
            if (curr->size >= size + sizeof(Block) + 4u) {
                Block* split = (Block*)((uint8_t*)curr + sizeof(Block) + size);
                split->size = curr->size - size - sizeof(Block);
                split->is_free = 1;
                split->next = curr->next;

                curr->size = size;
                curr->next = split;
            }
            curr->is_free = 0;
            return (void*)((uint8_t*)curr + sizeof(Block));
        }
        curr = curr->next;
    }

    return NULL;
}

void* calloc(size_t count, size_t size) {
    if (count == 0 || size == 0) return NULL;
    if (size > (size_t)-1 / count) return NULL;

    size_t total = count * size;
    void* ptr = malloc(total);
    if (ptr != NULL) {
        uint8_t* p = (uint8_t*)ptr;
        for (size_t i = 0; i < total; ++i) {
            p[i] = 0;
        }
    }
    return ptr;
}

void free(void* ptr) {
    if (ptr == NULL || g_head == NULL) {
        return;
    }

    Block* block = g_head;
    while (block != NULL) {
        if ((uint8_t*)block + sizeof(Block) == (uint8_t*)ptr) {
            if (block->is_free) {
                return;
            }
            block->is_free = 1;
            break;
        }
        block = block->next;
    }

    if (block == NULL) {
        return;
    }

    Block* curr = g_head;
    while (curr != NULL && curr->next != NULL) {
        if (curr->is_free && curr->next->is_free) {
            curr->size += sizeof(Block) + curr->next->size;
            curr->next = curr->next->next;
        } else {
            curr = curr->next;
        }
    }
}