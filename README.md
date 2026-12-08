# Exclusão mútua na escrita de `view[1]`: modelagem formal em TLA+

| | |
|---|---|
| **Disciplina** | Teoria da Computação |
| **Curso** | Bacharelado em Ciência da Computação, IFG Câmpus Anápolis |
| **Professor** | Alessandro Rodrigues e Silva |
| **Aluno** | Caio César |

## Resposta

> **Propriedade:** "Apenas um worker por vez deve acessar `view[1]` para escrita."

**A propriedade é VIOLADA.** O programa foi modelado em TLA+ com os 9 workers de `main14.2.js`. O verificador de modelos TLC encontrou execuções em que dois workers estão ao mesmo tempo no laço que escreve em `view[1]`. As saídas completas do TLC estão em [`resultados/`](resultados/).

## Conteúdo do repositório

| Arquivo | O que é |
|---|---|
| [`EscritaView1.tla`](EscritaView1.tla) | Especificação TLA+ do programa e da propriedade |
| [`EscritaView1.cfg`](EscritaView1.cfg) | Configuração do TLC, cenário 1: o programa original |
| [`EscritaView1_notify.cfg`](EscritaView1_notify.cfg) | Configuração do TLC, cenário 2: só execuções em que todo worker bloqueia no `wait` |
| [`resultados/`](resultados/) | Saída do TLC para os dois cenários, sem edição |
| [`codigo-original/`](codigo-original/) | `ex14.2.html`, `main14.2.js` e `worker14.2.js` fornecidos, sem alterações |
| [`ferramentas/tla2tools.jar`](ferramentas/) | TLC v1.8.0, do projeto oficial [tlaplus/tlaplus](https://github.com/tlaplus/tlaplus) (licença MIT), incluído para rodar o modelo sem baixar nada |

## 1. O código analisado

`main14.2.js` cria 9 workers e um `SharedArrayBuffer` lido como `Int32Array` (`view`). A posição `view[0]` é o sinal de sincronização (0 = esperar) e `view[1]` é o contador compartilhado.

Thread principal ([`main14.2.js`](codigo-original/main14.2.js)):

```js
Atomics.store(view,0,0);          // linha 16
worker.postMessage(buffer); ...   // linhas 17-25: envia o buffer aos 9 workers
while (x > 0) {                   // linhas 26-30: soma 90000 em view[1]
    view[1]=view[1]+1; x--;
}
Atomics.store(view,0,1);          // linha 31: libera os workers
Atomics.notify(view,0);           // linha 32: acorda quem está esperando
```

Cada worker ([`worker14.2.js`](codigo-original/worker14.2.js)):

```js
Atomics.wait(view,0,0);           // linha 4:  espera enquanto view[0] == 0
Atomics.store(view,0,0);          // linha 5:  volta view[0] para 0
while (x > 0) {                   // linhas 7-11: ESCRITA em view[1]
    view[1]=view[1]-1; x--;
}
Atomics.store(view,0,1);          // linha 12: devolve view[0] = 1
Atomics.notify(view,0,1);         // linha 13: acorda um worker
```

A intenção do autor é que o primeiro worker a passar do `wait` "segure a vez" zerando `view[0]` e, ao terminar, passe a vez ao próximo. A pergunta do trabalho é se isso garante que só um worker por vez escreva em `view[1]`.

## 2. Semântica de `Atomics.wait` e `Atomics.notify`

Seguindo a especificação ECMAScript, como pede o enunciado, nenhuma das duas primitivas é um lock:

- **`Atomics.wait(view, 0, 0)`** compara e suspende num único passo atômico. Se `view[0] === 0`, o worker é suspenso. Se não, a chamada retorna `"not-equal"` na hora. Ela não registra posse e não altera `view[0]`. O código também não testa o valor de retorno.
- **`Atomics.notify(view, 0, n)`** acorda até `n` agentes suspensos em `view[0]`, sem regra sobre quais. Não confere o valor de `view[0]` e não dá exclusividade a ninguém. Sem o terceiro argumento, `n = +∞`, ou seja, acorda todos.

No modelo, isso vira três decisões:

- o `wait` é uma **guarda** sobre `view0`;
- o `notify` só move workers de `bloqueado` para `liberado`;
- **nenhuma parte do modelo impõe exclusividade.** A exclusividade é apenas verificada.

## 3. O modelo ([`EscritaView1.tla`](EscritaView1.tla))

### Variáveis

| Variável | Significado |
|---|---|
| `view0` | valor de `view[0]` (0 ou 1) |
| `main` | próxima instrução da thread principal |
| `pc[w]` | próxima instrução do worker `w` (contador de programa) |

O contador `view[1]` não precisa virar variável. A propriedade pergunta **quem** está escrevendo, e isso é dado por `pc[w] = "escrevendo"`, não pelo valor do contador.

### Estados

Cada worker tem estados explícitos, e os estados lógicos descritos no enunciado aparecem todos:

| `pc[w]` | Onde o worker está em `worker14.2.js` | Estado lógico do enunciado |
|---|---|---|
| `inativo` | antes do `onmessage` | não está tentando avançar |
| `observando` | vai executar `Atomics.wait` (linha 4) | observa uma condição |
| `bloqueado` | suspenso dentro do `Atomics.wait` | bloqueado |
| `liberado` | saiu do `wait` e vai executar `Atomics.store(view,0,0)` (linha 5) | executando código após o desbloqueio |
| `escrevendo` | no laço `view[1] = view[1] - 1` (linhas 7-11) | executando código após o desbloqueio: **escrita em `view[1]`** |
| `restaurando` | vai executar `Atomics.store(view,0,1)` (linha 12) | pode, ou não, restaurar a condição observada |
| `notificando` | vai executar `Atomics.notify(view,0,1)` (linha 13) | avisa os bloqueados |
| `fim` | terminou o `onmessage` | — |

A thread principal passa por `postMessage` (linhas 17-25) → `incrementa` (26-30) → `store1` (31) → `notify` (32) → `fim`.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> inativo
    inativo --> observando: Recebe
    observando --> bloqueado: Wait com view0 = 0
    observando --> liberado: Wait com view0 ≠ 0
    bloqueado --> liberado: notify
    liberado --> escrevendo: Store0, view0 ← 0
    escrevendo --> restaurando: FimLaco
    restaurando --> notificando: Store1, view0 ← 1
    notificando --> fim: Notify, acorda até 1
    fim --> [*]
    classDef critico fill:#f8d7da,stroke:#b02a37,color:#000
    class escrevendo critico
```

### Ações

| Ação TLA+ | Código | Efeito no modelo |
|---|---|---|
| `MainPostMessage` | main, linhas 17-25 | a partir daqui os workers podem receber o buffer |
| `MainIncrementa` | main, linhas 26-30 | fim do laço da thread principal |
| `MainStore1` | main, linha 31 | `view0 ← 1` |
| `MainNotify` | main, linha 32 | acorda **todos** os bloqueados |
| `Recebe(w)` | worker, linhas 1-3 | `inativo → observando`, só depois do `postMessage` |
| `Wait(w)` | worker, linha 4 | `observando → bloqueado` se `view0 = 0`; senão `observando → liberado` |
| `Store0(w)` | worker, linha 5 | `view0 ← 0` e `liberado → escrevendo` |
| `FimLaco(w)` | worker, linhas 7-11 | `escrevendo → restaurando` |
| `Store1(w)` | worker, linha 12 | `view0 ← 1` e `restaurando → notificando` |
| `Notify(w)` | worker, linha 13 | acorda até 1 bloqueado e `notificando → fim` |
| `Terminou` | — | todos em `fim`: o programa acabou. Sem este passo, o TLC acusaria o fim normal como deadlock |

O `Atomics.notify` é escrito uma vez só e serve aos dois casos (`n` = todos na principal, `n` = 1 no worker):

```tla
Acordaveis(n) ==
    {S \in SUBSET Bloqueados : Cardinality(S) = Min(n, Cardinality(Bloqueados))}

Acorda(S, f) == [w \in Workers |-> IF w \in S THEN "liberado" ELSE f[w]]
```

`Acordaveis(n)` contém **todos** os grupos de workers que o `notify` poderia acordar. Como o TLC testa cada um deles, o modelo cobre qualquer escolha que o ambiente de execução faça.

### A propriedade

```tla
EscritaExclusiva ==
    \A a, b \in Workers :
        (pc[a] = "escrevendo" /\ pc[b] = "escrevendo") => a = b
```

A fórmula diz: se os workers `a` e `b` estão escrevendo em `view[1]` no mesmo estado, então `a` e `b` são o mesmo worker. Ela é verificada como **invariante**, ou seja, precisa valer em todo estado alcançável (`□ EscritaExclusiva`). Também é verificado `TypeOK`, que confere os tipos das variáveis.

### Abstrações e por que elas não mudam a resposta

- **Laços de 90.000 e 10.000 voltas viram um único estado** (`incrementa` e `escrevendo`). A propriedade pergunta se dois workers podem estar dentro do laço ao mesmo tempo, não quantas voltas eles dão. Além disso, o laço não toca em `view[0]`.
- **As 9 chamadas a `postMessage` viram um passo só.** Durante elas `view[0]` vale 0, então nenhum worker passa do `wait`.
- **O `setTimeout` (linhas 34-37) não é modelado.** Ele só lê `view[1]`.
- **`crossOriginIsolated` é considerado verdadeiro.** Caso contrário, o programa para na linha 2 e não há o que verificar.
- **A thread principal escreve em `view[1]`, mas não é um worker**, então fica fora da propriedade. Ela também só escreve antes da linha 31, quando `view[0]` ainda vale 0 e nenhum worker passou do `wait`.

## 4. Resultado da verificação

| Cenário | Configuração | Workers | `EscritaExclusiva` | Estados distintos explorados | Tamanho do contraexemplo |
|---|---|---|---|---:|---:|
| 1: programa original | `EscritaView1.cfg` | 9 | **violada** | 14.435 | 10 estados |
| 2: todo worker bloqueia no `wait` | `EscritaView1_notify.cfg` | 9 | **violada** | 14.532 | 11 estados |

O TLC faz busca em largura, então cada contraexemplo é o **mais curto possível**. Nas tabelas abaixo só aparecem `w1` e `w2`, porque os outros sete workers ficam `inativo` o tempo todo. O passo-a-passo completo está nos arquivos de [`resultados/`](resultados/).

### Cenário 1: dois workers passam direto pelo `wait`

Saída: [`resultados/cenario1_codigo_original.txt`](resultados/cenario1_codigo_original.txt)

| Estado | Ação | Linha do código | `view0` | `main` | `w1` | `w2` |
|---:|---|---|:-:|---|---|---|
| 1 | estado inicial | main 16 | 0 | `postMessage` | `inativo` | `inativo` |
| 2 | `MainPostMessage` | main 17-25 | 0 | `incrementa` | `inativo` | `inativo` |
| 3 | `MainIncrementa` | main 26-30 | 0 | `store1` | `inativo` | `inativo` |
| 4 | `MainStore1` | main 31 | **1** | `notify` | `inativo` | `inativo` |
| 5 | `Recebe(w1)` | worker 1-3 | 1 | `notify` | `observando` | `inativo` |
| 6 | `Wait(w1)` | worker 4 | 1 | `notify` | `liberado` | `inativo` |
| 7 | `Recebe(w2)` | worker 1-3 | 1 | `notify` | `liberado` | `observando` |
| 8 | `Wait(w2)` | worker 4 | 1 | `notify` | `liberado` | `liberado` |
| 9 | `Store0(w1)` | worker 5 | 0 | `notify` | `escrevendo` | `liberado` |
| 10 | `Store0(w2)` | worker 5 | 0 | `notify` | **`escrevendo`** | **`escrevendo`** |

A thread principal já gravou `view[0] = 1` quando `w1` e `w2` chegam ao `wait`. Como `view[0] ≠ 0`, os dois retornam na hora (estados 6 e 8). Só depois `w1` zera `view[0]` (estado 9), e aí `w2` já tinha passado. Os dois entram no laço e escrevem em `view[1]` ao mesmo tempo.

A violação acontece **antes** do `Atomics.notify` da principal. Basta o `wait` e o `store` do worker serem passos separados.

### Cenário 2: o `notify` acorda todos de uma vez

Saída: [`resultados/cenario2_notify.txt`](resultados/cenario2_notify.txt)

Aqui a restrição `SoPassaQuemBloqueou` descarta todo estado em que um worker vai executar o `wait` com `view[0] = 1`. Assim o TLC só considera execuções em que todo worker realmente espera, e mesmo assim encontra a violação:

| Estado | Ação | Linha do código | `view0` | `main` | `w1` | `w2` |
|---:|---|---|:-:|---|---|---|
| 1 | estado inicial | main 16 | 0 | `postMessage` | `inativo` | `inativo` |
| 2 | `MainPostMessage` | main 17-25 | 0 | `incrementa` | `inativo` | `inativo` |
| 3 | `MainIncrementa` | main 26-30 | 0 | `store1` | `inativo` | `inativo` |
| 4 | `Recebe(w1)` | worker 1-3 | 0 | `store1` | `observando` | `inativo` |
| 5 | `Wait(w1)` | worker 4 | 0 | `store1` | `bloqueado` | `inativo` |
| 6 | `Recebe(w2)` | worker 1-3 | 0 | `store1` | `bloqueado` | `observando` |
| 7 | `Wait(w2)` | worker 4 | 0 | `store1` | `bloqueado` | `bloqueado` |
| 8 | `MainStore1` | main 31 | **1** | `notify` | `bloqueado` | `bloqueado` |
| 9 | `MainNotify` | main 32 | 1 | `fim` | `liberado` | `liberado` |
| 10 | `Store0(w1)` | worker 5 | 0 | `fim` | `escrevendo` | `liberado` |
| 11 | `Store0(w2)` | worker 5 | 0 | `fim` | **`escrevendo`** | **`escrevendo`** |

Os dois workers bloqueiam corretamente (estados 5 e 7). Então a principal chama `Atomics.notify(view, 0)` sem o terceiro argumento, o que acorda os dois de uma vez (estado 9). Nenhum deles reconfere `view[0]` e ambos entram no laço.

Na prática este é o cenário mais provável: as 90.000 voltas da principal dão tempo de os 9 workers bloquearem antes da linha 31.

## 5. Conclusão

A propriedade **"apenas um worker por vez deve acessar `view[1]` para escrita" é violada**, por dois motivos complementares:

1. **Verificar e ocupar são passos separados.** O `Atomics.wait` (linha 4) só observa `view[0]`, e o `Atomics.store(view,0,0)` que "ocupa a vez" vem depois (linha 5). Nesse intervalo outros workers veem o mesmo valor e também passam (cenário 1).
2. **O `Atomics.notify` não concede exclusividade.** Ele só acorda; quem acorda não reconfere `view[0]`. O `notify` sem contagem da linha 32 acorda todos os bloqueados de uma vez (cenário 2).

O efeito observável vem de `view[1] = view[1] - 1` não ser atômico: o worker lê, subtrai e grava. Com dois workers no laço, atualizações se perdem. O valor impresso pelo `setTimeout`, que deveria ser 90.000 − 9 × 10.000 = 0, pode sair diferente.

Para garantir a propriedade, o worker precisaria testar e ocupar `view[0]` numa única operação atômica e voltar a testar sempre que acordasse. Isso pode ser feito com `Atomics.compareExchange` em laço, usando 1 = livre e 0 = ocupado:

```js
while (Atomics.compareExchange(view, 0, 1, 0) !== 1) {
    Atomics.wait(view, 0, 0);
}
```

## 6. Como rodar

O único requisito é ter **Java 11 ou superior** (confira com `java -version`). O TLC já está em `ferramentas/`. Na pasta do repositório, o mesmo comando funciona no Windows, no Linux e no macOS:

```bash
# Cenário 1: programa original
java -jar ferramentas/tla2tools.jar -config EscritaView1.cfg EscritaView1.tla

# Cenário 2: só execuções em que todo worker bloqueia no wait
java -jar ferramentas/tla2tools.jar -config EscritaView1_notify.cfg EscritaView1.tla
```

Cada execução leva cerca de 2 segundos e termina com:

```
Error: Invariant EscritaExclusiva is violated.
Error: The behavior up to this point is:
```

Em seguida vem o contraexemplo, estado por estado, igual ao dos arquivos em `resultados/`. O TLC também cria a pasta `states/` e arquivos `EscritaView1_TTrace_*`, que podem ser apagados e estão no `.gitignore`.

**Conferência do modelo:** troque a linha `CONSTANT` de `EscritaView1.cfg` para `Workers = {w1}`. O TLC passa a terminar com `No error has been found`: com um único worker a propriedade vale, o que mostra que a falha vem da concorrência entre workers e não do modelo.

**No VS Code:** com a extensão *TLA+* (`tlaplus.vscode-ide`), abra `EscritaView1.tla` e rode o comando **TLA+: Check model with TLC**. Ele usa o `EscritaView1.cfg` automaticamente.
