# Exclusão mútua na escrita de `view[1]`: modelagem formal em TLA+

| | |
|---|---|
| **Disciplina** | Teoria da Computação |
| **Curso** | Bacharelado em Ciência da Computação, IFG Câmpus Anápolis |
| **Professor** | Alessandro Rodrigues e Silva |
| **Aluno** | Caio César |

## Resposta

> **Propriedade:** "Apenas um worker por vez deve acessar `view[1]` para escrita."

**A propriedade é VIOLADA.** O programa de [`codigo-original/`](codigo-original/) foi modelado em TLA+ com os seus 9 workers. O verificador de modelos TLC encontrou execuções em que dois workers escrevem em `view[1]` ao mesmo tempo, por dois caminhos:

1. **Dois workers passam direto pelo `wait`.** O `Atomics.wait` (linha 4 do worker) só *observa* `view[0]`. Quem "ocupa a vez" é o `Atomics.store(view,0,0)` da linha 5, um passo depois. Se `view[0]` já vale 1, dois workers passam pelo `wait` antes que qualquer um deles o zere.
2. **O `notify` da thread principal acorda todos.** O `Atomics.notify(view,0)` da linha 32 do main, sem o terceiro argumento, acorda todos os workers bloqueados de uma vez, e nenhum deles confere `view[0]` de novo.

O conflito acontece só entre os workers: a thread principal nunca escreve junto com eles. As saídas completas do TLC estão em [`resultados/`](resultados/).

## Como rodar

O único requisito é **Java 11 ou superior** (confira com `java -version`), porque o TLC já está em `ferramentas/`. Na pasta do repositório, os comandos são os mesmos no Windows, no Linux e no macOS:

```bash
# Cenário 1: o programa original
java -jar ferramentas/tla2tools.jar -config EscritaView1.cfg EscritaView1.tla

# Cenário 2: só execuções em que todo worker bloqueia no wait
java -jar ferramentas/tla2tools.jar -config EscritaView1_notify.cfg EscritaView1.tla

# Cenário 3: exploração de todos os estados
java -jar ferramentas/tla2tools.jar -config EscritaView1_completo.cfg EscritaView1.tla
```

| Cenário | Tempo | O TLC termina com | Significado |
|:-:|:-:|---|---|
| 1 | ~2 s | `Error: Invariant EscritaExclusiva is violated.` e o passo a passo | violação pelo caminho 1 |
| 2 | ~2 s | `Error: Invariant EscritaExclusiva is violated.` e o passo a passo | violação pelo caminho 2 |
| 3 | ~10 s | `Model checking completed. No error has been found.` | a principal nunca escreve junto com um worker, e nenhuma execução trava |

Ao rodar, o TLC cria a pasta `states/` e arquivos `EscritaView1_TTrace_*`, que podem ser apagados.

**Conferência do modelo:** troque os workers de `EscritaView1.cfg` para `Workers = {w1}` e rode o cenário 1. Ele termina sem erro, porque com um único worker não há conflito. Isso mostra que a violação vem da concorrência entre workers, e não de um defeito do modelo.

**No VS Code:** instale a extensão *TLA+* (`tlaplus.vscode-ide`), abra `EscritaView1.tla` e rode o comando **TLA+: Check model with TLC**. Ele usa o `EscritaView1.cfg` automaticamente.

<details>
<summary><b>Pelo TLA+ Toolbox (interface gráfica)</b></summary>

O Toolbox é o programa gráfico oficial do TLA+. Ele não lê os arquivos `.cfg`, então a configuração é feita à mão:

1. Baixe o Toolbox na [página da versão 1.8.0 do TLA+](https://github.com/tlaplus/tlaplus/releases/tag/v1.8.0). No Windows, o arquivo é `TLAToolbox-1.8.0-win32.win32.x86_64.zip`. Descompacte e abra o `toolbox.exe`, que já traz o próprio Java.
2. Vá em **File → Open Spec → Add New Spec...**, escolha `EscritaView1.tla` em *Root-module file* e clique em **Finish**.
3. Vá em **TLC Model Checker → New Model...** e confirme o nome sugerido.
4. Na aba **Model Overview**:
   - em *What is the behavior spec?*, escolha **Temporal formula** e escreva `Spec`;
   - em *What is the model?*, dê dois cliques em `Workers`, marque **Set of model values** e escreva `{w1, w2, w3, w4, w5, w6, w7, w8, w9}`;
   - em *What to check?*, deixe **Deadlock** marcado e adicione `TypeOK` e `EscritaExclusiva` em **Invariants**.
5. Clique no botão verde ▶ (*Run TLC*). A violação e o passo a passo aparecem na janela **TLC Errors**.

Os outros cenários usam o mesmo modelo, com uma mudança cada:

- **Cenário 2:** na aba **Spec Options** (*Advanced Options* em versões antigas), escreva `SoPassaQuemBloqueou` em **State Constraint**.
- **Cenário 3:** use `{w1, w2, w3, w4, w5, w6}` em `Workers` e troque o invariante `EscritaExclusiva` por `PrincipalSozinha`.

</details>

## Arquivos

| Arquivo | Conteúdo |
|---|---|
| [`EscritaView1.tla`](EscritaView1.tla) | Modelo TLA+ do programa e das propriedades |
| [`EscritaView1.cfg`](EscritaView1.cfg), [`EscritaView1_notify.cfg`](EscritaView1_notify.cfg), [`EscritaView1_completo.cfg`](EscritaView1_completo.cfg) | Configurações dos cenários 1, 2 e 3 |
| [`resultados/`](resultados/) | Saída do TLC em cada cenário, sem edição |
| [`codigo-original/`](codigo-original/) | `ex14.2.html`, `main14.2.js` e `worker14.2.js`, sem alterações |
| [`ferramentas/tla2tools.jar`](ferramentas/) | TLC v1.8.0, do projeto oficial [tlaplus/tlaplus](https://github.com/tlaplus/tlaplus) (licença MIT) |

## O modelo

### Semântica de `Atomics.wait` e `Atomics.notify`

Como pede o enunciado, nenhuma das duas primitivas é tratada como um lock:

- **`Atomics.wait(view, 0, 0)`** é uma guarda: compara e suspende num único passo atômico. Se `view[0] ≠ 0`, a chamada retorna na hora, e o código não testa o valor de retorno.
- **`Atomics.notify(view, 0, n)`** só acorda até `n` workers bloqueados, escolhidos de forma não determinística, sem conferir `view[0]` e sem dar exclusividade a ninguém. Sem o terceiro argumento, acorda todos. No modelo, `Acordaveis(n)` gera todos os grupos de workers que podem ser acordados, e o TLC testa cada um deles.
- **Nenhuma parte do modelo impõe exclusividade.** Ela apenas é verificada.

### Estados

As variáveis são `view0` (o valor de `view[0]`), `main` (o ponto em que está a thread principal) e `pc[w]` (o ponto em que está cada worker). Os estados de cada worker cobrem todos os estados lógicos descritos no enunciado:

| `pc[w]` | Onde o worker está em `worker14.2.js` | Estado lógico do enunciado |
|---|---|---|
| `inativo` | antes do `onmessage` | não está tentando avançar |
| `observando` | vai executar `Atomics.wait` (linha 4) | observa uma condição |
| `bloqueado` | suspenso dentro do `Atomics.wait` | bloqueado |
| `liberado` | saiu do `wait`; vai executar `Atomics.store(view,0,0)` (linha 5) | executando código após o desbloqueio |
| `escrevendo` | laço `view[1] = view[1] - 1` (linhas 7-11) | executando código após o desbloqueio: **escrita em `view[1]`** |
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

### Propriedades

```tla
EscritaExclusiva ==
    \A a, b \in Workers :
        (pc[a] = "escrevendo" /\ pc[b] = "escrevendo") => a = b
```

Esta é a propriedade do trabalho: se os workers `a` e `b` estão escrevendo em `view[1]` no mesmo estado, então são o mesmo worker. Ela é verificada como **invariante**, ou seja, precisa valer em todo estado alcançável (`□ EscritaExclusiva`).

```tla
PrincipalSozinha ==
    main = "incrementa" => \A w \in Workers : pc[w] # "escrevendo"
```

Esta é uma propriedade auxiliar: enquanto a principal está no seu laço sobre `view[1]`, nenhum worker escreve. `TypeOK` também é verificado e confere os tipos das variáveis.

### Simplificações e por que não mudam a resposta

- **Os laços de 90.000 e 10.000 voltas viram um único estado** (`incrementa` e `escrevendo`). A pergunta é se dois workers podem estar dentro do laço ao mesmo tempo, não quantas voltas eles dão.
- **O valor de `view[1]` não é modelado.** Quem está escrevendo já é dado por `pc[w] = "escrevendo"`.
- **As 9 chamadas a `postMessage` viram um passo só.** Durante elas, `view[0]` vale 0 e nenhum worker passa do `wait`.
- **O `setTimeout` não é modelado**, porque só lê `view[1]`.
- **`crossOriginIsolated` é considerado verdadeiro.** Caso contrário, o programa para na linha 2.

## Contraexemplos encontrados pelo TLC

Nos cenários 1 e 2, o TLC faz busca em largura e para no primeiro erro, então o contraexemplo é o **mais curto possível**. As tabelas mostram só `w1` e `w2`, porque os outros sete workers ficam `inativo` o tempo todo.

### Cenário 1: dois workers passam direto pelo `wait`

Saída completa: [`resultados/cenario1_codigo_original.txt`](resultados/cenario1_codigo_original.txt), com 14.435 estados explorados.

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

Quando `w1` e `w2` chegam ao `wait`, `view[0]` já vale 1, então os dois passam direto (estados 6 e 8). `w1` só zera `view[0]` no estado 9, quando `w2` já tinha passado. A violação acontece antes mesmo do `notify` da thread principal.

### Cenário 2: o `notify` acorda todos de uma vez

Saída completa: [`resultados/cenario2_notify.txt`](resultados/cenario2_notify.txt), com 14.532 estados explorados.

Aqui a restrição `SoPassaQuemBloqueou` descarta os estados em que um worker vai executar o `wait` com `view[0] = 1`. Assim, o TLC só considera execuções em que todo worker realmente espera:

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

Os dois workers bloqueiam corretamente (estados 5 e 7), mas o `notify` sem contagem acorda os dois juntos (estado 9). Na prática, este é o caso mais provável: as 90.000 voltas da principal dão tempo de os 9 workers bloquearem antes da linha 31.

### Cenário 3: exploração completa

Saída completa: [`resultados/cenario3_completo.txt`](resultados/cenario3_completo.txt)

O TLC percorre **todos** os 829.232 estados alcançáveis e não encontra erro nenhum. Isso confirma duas coisas:

- **`PrincipalSozinha` vale**, então a violação acontece só entre os workers;
- **nenhuma execução trava**, porque a checagem de deadlock fica ligada e todo caminho termina com todos os workers em `fim`.

Foram usados 6 workers porque o número de estados cresce cerca de 8,6 vezes a cada worker a mais (4 → 11.096; 5 → 96.622; 6 → 829.232); com 9 seriam centenas de milhões. O resultado de `PrincipalSozinha` não depende dessa quantidade: enquanto a principal está no laço, `view[0]` vale 0 e ninguém chamou `notify`, então nenhum worker passa do `wait`.

## Como corrigir

Como `view[1] = view[1] - 1` não é atômico (o worker lê, subtrai e grava), dois workers no laço ao mesmo tempo perdem atualizações. Por isso, o valor impresso pelo `setTimeout`, que deveria ser 90.000 − 9 × 10.000 = 0, pode sair diferente.

Para garantir a propriedade, o worker precisa testar e ocupar `view[0]` numa única operação atômica, e testar de novo sempre que acordar. Com `Atomics.compareExchange` em laço, usando 1 = livre e 0 = ocupado:

```js
while (Atomics.compareExchange(view, 0, 1, 0) !== 1) {
    Atomics.wait(view, 0, 0);
}
```
