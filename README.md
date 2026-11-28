# MiniSO-em-C

MiniSO-em-C e um projeto educacional de sistema operacional para x86. O projeto
tem dois alvos independentes: um kernel i386 protegido com interface grafica e
um prototipo DOS de 16 bits em real mode. O objetivo atual da interface e
aproximar visualmente a GUI do kernel da aplicacao SDL2 em `GUI/`. O DOS16
continua separado; nao faz parte do kernel nem da meta da GUI.

## Estado do projeto

**Progresso estimado da GUI: cerca de 60%.** E uma estimativa subjetiva do
trabalho para aproximar a aparencia e a interacao da GUI do kernel i386 da
referencia SDL2; nao mede linhas de codigo. Nao inclui DOS16, sistema de
arquivos nem execucao de processos ELF. A estimativa anterior de 45% considerava
uma integracao DOS/GUI que nao faz parte do objetivo.

## O que ja funciona

### Kernel i386 e GUI

O alvo principal fica em [`DOSPROJECT/kernel/`](DOSPROJECT/kernel/). Ele inicia
via GRUB/Multiboot, configura GDT, interrupcoes e paginacao, usa framebuffer e
entrada PS/2 e oferece uma GUI inspirada no Windows 95. O kernel tambem contem
experimentos independentes de armazenamento MiniSOFS e aplicativos ELF32 em
ring 3; eles nao sao requisitos para a meta visual da GUI. Ha ainda shell,
ferramentas de memoria e jogos. Veja o
[README do kernel](DOSPROJECT/kernel/README.md) para detalhes e comandos.

### DOS16 e biblioteca C

O alvo separado fica em [`DOSPROJECT/kernel/dos16/`](DOSPROJECT/kernel/dos16/).
Ele inicializa em real mode, usa um disquete FAT12 gravavel e implementa um
subconjunto de `INT 21h`, comandos de arquivo, subdiretorios FAT12 de ate 14
clusters, `AUTOEXEC.BAT`, scripts `.BAT`, `PATH`, redirecionamento, programas
`.COM` e um subconjunto de `.EXE` MZ.

`LibsC` fornece `malloc`, `calloc` e `free` para programas C `.COM`. A biblioteca
e ligada estaticamente a cada programa e fornece uma heap de 16 KiB por
programa. `MEMDEMO` exercita essa biblioteca. Consulte o
[README do DOS16](DOSPROJECT/kernel/dos16/README.md).

### Aplicacao para Windows

[`GUI/`](GUI/) contem uma aplicacao SDL2 para o Windows. Ela e independente do
kernel freestanding e nao e a GUI incluida na ISO. Ela e a referencia visual
para a GUI do kernel; recursos como explorador de arquivos e processos graficos
da aplicacao SDL2 nao fazem parte do objetivo de replicacao visual.

## O que falta na GUI

- Aproximar o desktop, janelas, botoes, menus, icones e cores da GUI do kernel
  aos da referencia SDL2.
- Refinar a navegacao por teclado e mouse e validar a aparencia em QEMU.

O DOS16 continua sendo um alvo didatico independente e **nao e compativel
integralmente com MS-DOS**. Seus comandos e servicos nao sao uma camada da GUI.

Integracao com DOS16, funcionalidades de sistema de arquivos e dependencia de
processos ELF estao fora do escopo da meta visual da GUI.

## Compilar e testar

No Debian/Ubuntu com as ferramentas indicadas no README do kernel:

```sh
make -C DOSPROJECT/kernel iso
make -C DOSPROJECT/kernel run
```

Para criar e testar a imagem DOS16 no QEMU:

```sh
make -C DOSPROJECT/kernel/dos16 image
make -C DOSPROJECT/kernel/dos16 test
make -C DOSPROJECT/kernel/dos16 run
```

Para criar a biblioteca C separadamente, use
`make -C DOSPROJECT/kernel/dos16 libc`. No prompt DOS16, execute `MEMDEMO`.

**Nota de build:** o Makefile do kernel i386 usa
`DOSPROJECT/src/program.mif` para gerar o programa RV16 embutido. Esse arquivo
esta ausente e marcado como removido nesta copia de trabalho; restaure-o para
que o build do alvo principal possa encontrar essa dependencia.
