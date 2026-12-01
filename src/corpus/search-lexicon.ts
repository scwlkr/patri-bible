const lexicalScalar = /^[\p{L}\p{M}\p{N}]$/u;
const dashJoiner = /^\p{Pd}$/u;
const apostropheJoiners = new Set(["'", "‘", "’", "ʼ", "＇"]);

function isLexicalScalar(value: string): boolean {
  return lexicalScalar.test(value);
}

function isInternalJoiner(value: string): boolean {
  return apostropheJoiners.has(value) || dashJoiner.test(value);
}

export function searchLexicalTokens(value: string): string[] {
  const scalars = [...value.normalize("NFC").toLowerCase().normalize("NFC")];
  const tokens: string[] = [];
  let current = "";

  const flush = () => {
    if (current) tokens.push(current);
    current = "";
  };

  for (let index = 0; index < scalars.length; index += 1) {
    const scalar = scalars[index]!;
    if (isInternalJoiner(scalar)) {
      if (current && isLexicalScalar(scalars[index + 1] ?? "")) continue;
      flush();
    } else if (isLexicalScalar(scalar)) {
      current += scalar;
    } else {
      flush();
    }
  }
  flush();
  return tokens;
}

export function searchTokensMatch(
  valueTokens: string[],
  queryTokens: string[],
  isPhrase: boolean,
): boolean {
  if (queryTokens.length === 0) return false;
  if (!isPhrase) {
    const values = new Set(valueTokens);
    return queryTokens.every((token) => values.has(token));
  }
  if (queryTokens.length > valueTokens.length) return false;
  for (let start = 0; start <= valueTokens.length - queryTokens.length; start += 1) {
    if (queryTokens.every((token, offset) => valueTokens[start + offset] === token)) return true;
  }
  return false;
}
