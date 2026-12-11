#!/usr/bin/env node
/**
 * ai-review.js — Revisor automatizado de Pull Requests (TF Aula 09)
 *
 * Lê um diff unificado (git diff) e analisa APENAS as linhas adicionadas,
 * procurando padrões de risco. Gera:
 *   - ai-review-report.md   (comentário formatado para o PR)
 *   - ai-review-result.json (contagem por severidade, usada pelo quality gate)
 *
 * Uso: node ai-review.js <arquivo.diff> [diretorio-de-saida]
 *
 * Quality gate: a decisão (bloquear ou não) fica no workflow, que lê
 * `critical` do JSON. CRITICAL bloqueia; WARNING/INFO só informam.
 *
 * Observação: é uma análise baseada em regras (heurística, no estilo
 * "lint de segurança"). No Learner Lab não há acesso a um LLM (Bedrock)
 * para o GitHub Actions; o README/ia-cicd-analise.md discute essa limitação.
 */
const fs = require('fs');
const path = require('path');

// Arquivos que não devem ser analisados (ex.: este próprio script, que contém os padrões).
const IGNORAR = [/^\.github\/scripts\/ai-review\.js$/, /package-lock\.json$/, /\.md$/];

// Extensões analisadas
const EXTENSOES = /\.(js|cjs|mjs|ts|jsx|tsx|json|ya?ml|env|sh|tf|py|properties|ini|conf)$|(^|\/)\.env[^/]*$/;

const REGRAS = [
  // ---------------------------------------------------------------- CRITICAL
  {
    id: 'AWS_KEY', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /\b(AKIA|ASIA)[0-9A-Z]{16}\b/,
    mensagem: 'Access Key da AWS hardcoded',
    sugestao: 'Remova a chave, revogue-a e use GitHub Secrets / variáveis de ambiente.',
  },
  {
    id: 'PRIVATE_KEY', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----/,
    mensagem: 'Chave privada commitada',
    sugestao: 'Nunca versione chaves privadas; use um secret manager.',
  },
  {
    id: 'HARDCODED_SECRET', severidade: 'CRITICAL', categoria: 'Segurança',
    // casa nomes compostos (DB_PASSWORD, apiKey, AWS_SECRET_ACCESS_KEY...), mas a palavra-chave
    // precisa TERMINAR o identificador (\b): evita falso positivo como `http_tokens = "required"`
    // (configuração de IMDSv2 no Terraform, detectada no PR #5).
    regex: /\w*(password|passwd|pwd|secret|api[_-]?key|token|access[_-]?key)\b['"]?\s*[:=]\s*['"`][^'"`\s]{4,}['"`]/i,
    mensagem: 'Credencial/segredo hardcoded',
    sugestao: 'Leia o valor de process.env (ou GitHub Secrets) em vez de deixá-lo no código.',
  },
  {
    id: 'EVAL', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /\beval\s*\(/,
    mensagem: 'Uso de eval() (execução de código arbitrário)',
    sugestao: 'Use JSON.parse ou lógica explícita; nunca execute strings como código.',
  },
  {
    id: 'NEW_FUNCTION', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /\bnew\s+Function\s*\(/,
    mensagem: 'new Function() equivale a eval()',
    sugestao: 'Evite gerar código dinamicamente a partir de strings.',
  },
  {
    id: 'SQL_INJECTION', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /(['"`])\s*(SELECT|INSERT|UPDATE|DELETE)\b[^'"`]*\1\s*\+|`\s*(SELECT|INSERT|UPDATE|DELETE)\b[^`]*\$\{/i,
    mensagem: 'Possível SQL injection (query montada por concatenação/interpolação)',
    sugestao: 'Use queries parametrizadas ($1, ?) do driver do banco.',
  },
  {
    id: 'COMMAND_INJECTION', severidade: 'CRITICAL', categoria: 'Segurança',
    regex: /\b(exec|execSync)\s*\(\s*(`[^`]*\$\{|['"][^'"]*['"]\s*\+)/,
    mensagem: 'Possível command injection (comando de shell montado com entrada dinâmica)',
    sugestao: 'Use execFile/spawn com lista de argumentos e valide a entrada.',
  },
  // ----------------------------------------------------------------- WARNING
  {
    id: 'EMPTY_CATCH', severidade: 'WARNING', categoria: 'Qualidade',
    regex: /catch\s*(\([^)]*\))?\s*\{\s*\}/,
    mensagem: 'Bloco catch vazio (erro engolido silenciosamente)',
    sugestao: 'Registre o erro (logger) ou trate/propague a exceção.',
  },
  {
    id: 'TLS_DISABLED', severidade: 'WARNING', categoria: 'Segurança',
    regex: /rejectUnauthorized\s*:\s*false|NODE_TLS_REJECT_UNAUTHORIZED\s*=\s*['"]?0/,
    mensagem: 'Verificação de certificado TLS desativada',
    sugestao: 'Mantenha a verificação de TLS habilitada em produção.',
  },
  {
    id: 'DEBUGGER', severidade: 'WARNING', categoria: 'Qualidade',
    regex: /^\s*debugger\s*;?\s*$/,
    mensagem: 'Instrução debugger esquecida',
    sugestao: 'Remova antes do merge.',
  },
  {
    id: 'INSECURE_HTTP', severidade: 'WARNING', categoria: 'Segurança',
    regex: /['"`]http:\/\/(?!localhost|127\.0\.0\.1|0\.0\.0\.0)[^'"`\s]+/,
    mensagem: 'URL externa usando HTTP sem TLS',
    sugestao: 'Prefira HTTPS para chamadas externas.',
  },
  {
    id: 'CORS_WILDCARD', severidade: 'WARNING', categoria: 'Segurança',
    regex: /origin\s*:\s*['"]\*['"]/,
    mensagem: 'CORS liberado para qualquer origem',
    sugestao: 'Restrinja as origens permitidas.',
  },
  // -------------------------------------------------------------------- INFO
  {
    id: 'CONSOLE_LOG', severidade: 'INFO', categoria: 'Boas práticas',
    regex: /\bconsole\.(log|debug)\s*\(/,
    mensagem: 'console.log em código de aplicação',
    sugestao: 'Use um logger estruturado (pino/winston) com níveis.',
  },
  {
    id: 'TODO', severidade: 'INFO', categoria: 'Manutenção',
    regex: /\/\/\s*(TODO|FIXME|HACK)\b/,
    mensagem: 'Comentário TODO/FIXME pendente',
    sugestao: 'Abra uma issue para não perder o acompanhamento.',
  },
  {
    id: 'VAR', severidade: 'INFO', categoria: 'Boas práticas',
    regex: /^\s*var\s+\w+/,
    mensagem: 'Uso de var',
    sugestao: 'Prefira const/let (escopo de bloco).',
  },
  {
    id: 'LOOSE_EQUALITY', severidade: 'INFO', categoria: 'Boas práticas',
    regex: /[^=!<>]==[^=]|!=[^=]/,
    mensagem: 'Comparação com ==/!= (coerção de tipo)',
    sugestao: 'Use === e !==.',
    apenasJs: true,
  },
];

const ORDEM = { CRITICAL: 0, WARNING: 1, INFO: 2 };
const ICONE = { CRITICAL: '🔴', WARNING: '🟡', INFO: '🔵' };

function parseDiff(texto) {
  const linhas = [];
  let arquivo = null;
  let numero = 0;
  for (const linha of texto.split(/\r?\n/)) {
    if (linha.startsWith('+++ ')) {
      const alvo = linha.slice(4).trim();
      arquivo = alvo === '/dev/null' ? null : alvo.replace(/^b\//, '');
      continue;
    }
    const hunk = linha.match(/^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@/);
    if (hunk) {
      numero = parseInt(hunk[1], 10);
      continue;
    }
    if (!arquivo) continue;
    if (linha.startsWith('+') && !linha.startsWith('+++')) {
      linhas.push({ arquivo, numero, conteudo: linha.slice(1) });
      numero++;
    } else if (linha.startsWith(' ')) {
      numero++;
    }
  }
  return linhas;
}

function analisar(linhasAdicionadas) {
  const achados = [];
  for (const { arquivo, numero, conteudo } of linhasAdicionadas) {
    if (IGNORAR.some((r) => r.test(arquivo))) continue;
    if (!EXTENSOES.test(arquivo)) continue;
    const ehJs = /\.(c|m)?(j|t)sx?$/.test(arquivo);
    for (const regra of REGRAS) {
      if (regra.apenasJs && !ehJs) continue;
      if (regra.regex.test(conteudo)) {
        achados.push({
          ...regra,
          arquivo,
          linha: numero,
          trecho: conteudo.trim().slice(0, 100),
        });
      }
    }
  }
  return achados.sort((a, b) => ORDEM[a.severidade] - ORDEM[b.severidade]);
}

function escaparTabela(texto) {
  return texto.replace(/\|/g, '\\|').replace(/`/g, "'");
}

function gerarRelatorio(achados, totalLinhas) {
  const cont = { CRITICAL: 0, WARNING: 0, INFO: 0 };
  achados.forEach((a) => cont[a.severidade]++);
  const bloqueado = cont.CRITICAL > 0;

  const md = [];
  md.push('<!-- ai-review-technova -->');
  md.push('## 🤖 AI Code Review - TechNova');
  md.push('');
  md.push(`**Linhas adicionadas analisadas:** ${totalLinhas}`);
  md.push('');
  md.push('| Severidade | Quantidade |');
  md.push('|---|---|');
  md.push(`| 🔴 CRITICAL | ${cont.CRITICAL} |`);
  md.push(`| 🟡 WARNING | ${cont.WARNING} |`);
  md.push(`| 🔵 INFO | ${cont.INFO} |`);
  md.push('');

  if (achados.length === 0) {
    md.push('✅ **Nenhum problema encontrado.** O PR pode seguir para revisão humana.');
  } else {
    md.push('### Achados detalhados');
    md.push('');
    md.push('| Sev. | Categoria | Arquivo:linha | Problema | Sugestão |');
    md.push('|---|---|---|---|---|');
    for (const a of achados) {
      md.push(`| ${ICONE[a.severidade]} ${a.severidade} | ${a.categoria} | \`${a.arquivo}:${a.linha}\` | ${a.mensagem}<br><sub>\`${escaparTabela(a.trecho)}\`</sub> | ${a.sugestao} |`);
    }
  }
  md.push('');
  md.push('---');
  md.push(bloqueado
    ? '⛔ **Quality gate: BLOQUEADO** — existem achados CRITICAL. Corrija antes do merge.'
    : '✅ **Quality gate: APROVADO** — sem achados CRITICAL (WARNING/INFO são apenas informativos).');
  md.push('');
  md.push('<sub>Análise automatizada por regras (heurística). Pode haver falsos positivos/negativos: a revisão humana continua obrigatória.</sub>');

  return { markdown: md.join('\n'), contagem: cont, bloqueado };
}

function main() {
  const [, , arquivoDiff, saida = '.'] = process.argv;
  if (!arquivoDiff) {
    console.error('Uso: node ai-review.js <arquivo.diff> [diretorio-de-saida]');
    process.exit(2);
  }
  const diff = fs.readFileSync(arquivoDiff, 'utf8');
  const linhas = parseDiff(diff);
  const achados = analisar(linhas);
  const { markdown, contagem, bloqueado } = gerarRelatorio(achados, linhas.length);

  fs.writeFileSync(path.join(saida, 'ai-review-report.md'), markdown + '\n');
  fs.writeFileSync(path.join(saida, 'ai-review-result.json'),
    JSON.stringify({ ...contagem, critical: contagem.CRITICAL, bloqueado, achados }, null, 2));

  process.stdout.write(markdown + '\n');
}

if (require.main === module) main();

module.exports = { parseDiff, analisar, gerarRelatorio, REGRAS };
