#include "mem.h"
#include <stdint.h>

static void dos_print(const char* str_dollar) {
    __asm__ volatile (
        "movb $0x09, %%ah\n\t"
        "int $0x21"
        :
        : "d"(str_dollar)
        : "ax", "cc", "memory"
    );
}

static void dos_print_uint(uint16_t val) {
    char buf[8];
    int pos = 0;
    if (val == 0) {
        buf[pos++] = '0';
    } else {
        char tmp[8];
        int t = 0;
        while (val > 0) {
            tmp[t++] = (char)('0' + (val % 10));
            val /= 10;
        }
        while (t > 0) {
            buf[pos++] = tmp[--t];
        }
    }
    buf[pos++] = '$';
    dos_print(buf);
}

static int test_heap_coalescing(void) {
    void* blocks[64];
    uint16_t count = 0;

    while (count < 64) {
        void* block = malloc(256);
        if (block == NULL) {
            break;
        }
        blocks[count++] = block;
    }

    if (count < 2) {
        for (uint16_t i = 0; i < count; ++i) {
            free(blocks[i]);
        }
        return 0;
    }

    free(blocks[0]);
    free(blocks[1]);
    void* merged = malloc(512);
    for (uint16_t i = 2; i < count; ++i) {
        free(blocks[i]);
    }
    if (merged == NULL) {
        return 0;
    }

    free(merged);
    return 1;
}

int main(void) {
    dos_print("Testando malloc/calloc no MiniSO-DOS...\r\n$");

    if (malloc((size_t)-1) != NULL || calloc((size_t)-1, 2u) != NULL) {
        dos_print("Erro: alocacao grande deveria falhar!\r\n$");
        return 1;
    }

    /* 1. Testa calloc (deve vir zerado) */
    uint16_t* vetor = (uint16_t*)calloc(10, sizeof(uint16_t));
    if (!vetor) {
        dos_print("Erro no calloc!\r\n$");
        return 1;
    }

    for (uint16_t i = 0; i < 10; ++i) {
        if (vetor[i] != 0) {
            dos_print("Erro: calloc nao zerou a memoria!\r\n$");
            free(vetor);
            return 1;
        }
    }
    dos_print("calloc zerado: OK\r\n$");

    for (uint16_t i = 0; i < 10; ++i) {
        vetor[i] = (uint16_t)((i + 1) * 100);
    }

    dos_print("vetor[4] = $");
    dos_print_uint(vetor[4]);
    dos_print("\r\n$");

    free(vetor);

    char* msg = (char*)malloc(64);
    if (!msg) {
        dos_print("Erro no malloc!\r\n$");
        return 1;
    }

    const char* ok = "Memoria alocada e liberada com sucesso!\r\n$";
    for (int i = 0; ok[i] != '\0'; ++i) {
        msg[i] = ok[i];
    }

    dos_print(msg);
    free(msg);

    if (!test_heap_coalescing()) {
        dos_print("Erro: fusao dos blocos livres falhou!\r\n$");
        return 1;
    }
    dos_print("malloc/free/coalescing: OK\r\n$");
    return 0;
}