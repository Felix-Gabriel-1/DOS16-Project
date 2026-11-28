# MiniSO-DOS 16-bit

Este e um alvo experimental separado do kernel i386 com GUI. Ele inicializa em
real mode, usa BIOS para entrada/saida e instala uma camada didatica pequena de
servicos `INT 21h`. O volume de boot e FAT12 e o prompt implementa `HELP`,
`VER`, `MEM`, `CLS`, `ECHO <texto>`, `DIR [padrao]`, `TYPE`, `CD`, `MD`, `RD`,
`DEL`, `REN`, `COPY`, `PATH`, `CALL`, redirecionamento `>` e programas
`.COM`/`.BAT` mais um subconjunto de executaveis MZ `.EXE`.

O codigo e uma implementacao independente. O repositorio arquivado
[microsoft/MS-DOS](https://github.com/microsoft/MS-DOS) contem fontes
historicas das versoes 1.25, 2.0 e 4.0 e informa que os arquivos estao sob
licenca MIT. Ele e usado como referencia de arquitetura e comportamento; este
alvo nao incorpora nem pretende ser uma distribuicao oficial do MS-DOS.

## Compilar e executar

No Debian/Ubuntu, instale GNU binutils, Make e QEMU. A partir da pasta do
kernel:

```sh
make -C dos16 image
make -C dos16 run
make -C dos16 test
```

O disco de boot e `dos16/build/miniso-dos16.img`. Para testar o boot e deixar
a saida serial visivel:

```sh
qemu-system-i386 -machine pc -m 16M -boot a \
  -drive file=dos16/build/miniso-dos16.img,format=raw,if=floppy \
  -serial stdio -monitor none
```

O setor de boot carrega um segundo estagio dos setores reservados. Esse estagio
procura `KERNEL.SYS` no diretorio raiz FAT12 e carrega seus clusters pela cadeia
da FAT, em vez de depender de uma posicao fixa dos dados.

`DIR` lista o diretorio atual e `TYPE` percorre cadeias FAT12 para exibir
arquivos. O prompt inclui `CD`, `MD`, `RD`, `DEL`, `REN` e `COPY`; os servicos
`INT 21h` tambem fornecem abrir/ler/fechar, criar/escrever, apagar/renomear
arquivos e criar/remover/trocar o diretorio atual. As alteracoes sao gravadas
no disquete, incluindo as duas copias da FAT. `COPY` transmite o arquivo em
blocos de 512 bytes e nao sobrescreve um destino existente. Subdiretorios
crescem pela cadeia FAT quando necessario, ate 14 clusters ou 224 entradas.

O shell pesquisa primeiro o diretorio atual e depois os diretorios simples
8.3 configurados por `PATH dir1;dir2`. `DIR` aceita curingas `*` e `?`.
Redirecionamento cria ou trunca um arquivo 8.3 no diretorio atual; `>>`,
aspas e redirecionamento de entrada nao estao implementados.

Na inicializacao, o shell executa `AUTOEXEC.BAT` se existir. Arquivos `.BAT`
executam comandos linha a linha; `CALL` permite scripts aninhados ate quatro
niveis, e `%1` a `%9` expandem os argumentos posicionais de cada script.
`SHIFT` avanca os argumentos posicionais e `%%` produz um `%` literal. Linhas
aceitam ate 79 caracteres, `REM` e rotulos iniciados por `:` sao ignorados.

O gerador inclui `README.TXT`, `HELLO.COM`, `RETURN.COM`, `ARGS.COM`,
`MZHELLO.EXE` e `BIG.BIN` para demonstracao; experimente `DIR`,
`TYPE README.TXT`, `HELLO`, `RETURN`, `ARGS um dois` e `MZHELLO` no prompt.
Um comando sem extensao procura primeiro `.COM` e depois `.EXE`. O exemplo MZ
usa uma entrada de relocacao, executa em segmento separado e termina por
`INT 21h/AH=4Ch`. `HELLO` termina por `INT 21h/AH=4Ch`, `RETURN` termina pelo
retorno ao PSP e `INT 20h`, e `ARGS` exibe a linha de argumentos armazenada no
PSP. `BIG.BIN` permite conferir tamanho de 32 bits no `DIR`; `TYPE BIG.BIN`
exibe o limite atual de leitura de 64 KiB.

## Biblioteca C para programas `.COM`

`LibsC` fornece `malloc`, `calloc` e `free` para programas C 16-bit. A heap e
estatica, tem 16 KiB por programa e o startup limpa `.bss` antes de chamar
`main`. Compile a biblioteca e o startup com:

```sh
make -C dos16 libc
```

Isso gera `dos16/build/libminisodos.a` e `dos16/build/crt0.o`. Para compilar um
programa C a partir de `DOSPROJECT/kernel/dos16` e linka-lo como `.COM`:

```sh
gcc -m16 -std=c11 -O2 -ffreestanding -fno-builtin -fno-pic -fno-pie \
  -fno-stack-protector -fno-unwind-tables \
  -fno-asynchronous-unwind-tables -mno-sse -mno-mmx \
  -ILibsC/include -c app.c -o build/app.o
ld -m elf_i386 -T linker_com.ld -o build/app.com \
  build/crt0.o build/app.o build/libminisodos.a
```

No codigo, inclua `mem.h` e chame as funcoes normalmente. A biblioteca e
estatica: as rotinas de alocacao sao ligadas dentro de cada `.COM`, e cada
programa recebe sua propria heap. `make -C dos16 test` executa `MEMDEMO` no
QEMU para verificar zero-inicializacao de `calloc`, alocacoes grandes,
`malloc`/`free` e fusao de blocos livres.

`make -C dos16 test` executa o fixture `FILEAPI` e cenarios de FAT, crescimento
de diretorios, comandos, MCB, programas `.COM`/`.EXE`, `AUTOEXEC.BAT`, `CALL`,
`PATH`, curingas e redirecionamento em imagens temporarias no QEMU. Tambem e
possivel inicializar a imagem manualmente e digitar `FILEAPI`; `[API OK]`
confirma as operacoes do fixture.

## O que este prototipo ainda nao faz

Este alvo continua sendo uma implementacao didatica, nao uma compatibilidade
completa com MS-DOS. Diretorios FAT12 limitam-se a 14 clusters/224 entradas e
os servicos de arquivo aceitam apenas um componente 8.3 por chamada, sem
travessia geral de caminhos; `PATH` tambem aceita apenas diretorios simples.
Curingas estao disponiveis somente em `DIR`, nao ha `INT 21h` FindFirst/FindNext,
e falta suporte a troca de unidade. Os arquivos `.BAT` nao implementam `IF`,
`GOTO` ou argumentos entre aspas contendo espacos. Ainda faltam
drivers/`CONFIG.SYS`, FCBs, ambientes DOS e mais variantes de `.EXE`/servicos
`INT 21h`. A memoria implementa um MCB inicial e `AH=48h/49h/4Ah`, mas PSP e
segmentos de programa continuam fixos; nao ha gerenciamento completo de
processos/ambientes nem fechamento automatico de todos os handles do processo.
`TYPE` limita o tamanho a 65535 bytes, `.COM` a 65024 bytes e o modulo MZ a
57344 bytes. O carregador exige que `KERNEL.SYS` esteja no diretorio raiz e
tenha no maximo 32 setores. A GUI atual depende do kernel protegido i386 e
continua no alvo principal.
