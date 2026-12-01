import { NativeSelect } from "../components/ui/native-select.tsx";
import { useState, type FormEvent } from "react";
import { FixtureLoadError, type FixturePassage, type FixturePassageTarget, type FixtureSearchHit, type FixtureSearchScope } from "../fixture-reader.ts";
import { Button } from "../components/ui/button.ts";
import { Input } from "../components/ui/input.tsx";

export function SearchPanel({
  passage,
  onClose,
  onOpen,
  onSearch,
}: {
  passage: FixturePassage;
  onClose: () => void;
  onOpen: (target: FixturePassageTarget) => void;
  onSearch: (query: string, scope: FixtureSearchScope) => FixtureSearchHit[];
}) {
  const [query, setQuery] = useState("");
  const [scopeValue, setScopeValue] = useState("all");
  const [results, setResults] = useState<FixtureSearchHit[] | null>(null);
  const [errorCode, setErrorCode] = useState<string | null>(null);

  const submit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    const scope: FixtureSearchScope = scopeValue === "old" || scopeValue === "new"
      ? { testament: scopeValue }
      : scopeValue.startsWith("book:")
        ? { bookID: scopeValue.slice(5) }
        : {};
    try {
      setResults(onSearch(query, scope));
      setErrorCode(null);
    } catch (error) {
      setResults(null);
      setErrorCode(error instanceof FixtureLoadError ? error.code : "SEARCH_UNAVAILABLE");
    }
  };

  return (
    <section className="search-panel" aria-labelledby="search-heading" onKeyDown={(event) => {
      if (event.key === "Escape") { event.preventDefault(); onClose(); }
    }}>
      <div className="search-heading">
        <div>
          <h2 id="search-heading">Exact</h2>
          <p>Current translation: {passage.translation.name}</p>
        </div>
        <Button type="button" aria-label="Close search" onClick={onClose}>Close</Button>
      </div>
      <form className="search-form" role="search" onSubmit={submit}>
        <label>
          <span>Exact words or quoted phrase</span>
          <Input
            autoFocus
            type="search"
            value={query}
            autoComplete="off"
            spellCheck={false}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={'Word or "quoted phrase"'}
            required
          />
        </label>
        <label>
          <span>Search in</span>
          <NativeSelect value={scopeValue} onChange={(event) => setScopeValue(event.target.value)}>
            <option value="all">All Scripture</option>
            {passage.navigation.testaments.map((testament) => (
              <optgroup label={testament.name} key={testament.id}>
                <option value={testament.id}>{testament.name}</option>
                {testament.books.map((book) => (
                  <option value={`book:${book.id}`} key={book.id}>{book.name}</option>
                ))}
              </optgroup>
            ))}
          </NativeSelect>
        </label>
        <Button type="submit" disabled={query.trim() === ""}>Search</Button>
      </form>

      {errorCode ? (
        <p className="search-status" role="alert">
          {errorCode === "SEARCH_QUERY_INVALID"
            ? "Enter exact words or one fully quoted phrase."
            : `The verified current translation could not be searched. ${errorCode}`}
        </p>
      ) : null}
      {results ? (
        <div className="search-output">
          <p
            className={`search-status${results.length === 0 ? " empty-state" : ""}`}
            role="status"
            aria-live="polite"
          >
            {results.length === 0
              ? "No exact matches."
              : `${results.length} exact ${results.length === 1 ? "match" : "matches"}.`}
          </p>
          {results.length > 0 ? (
            <ol className="search-results">
              {results.map((hit) => (
                <li key={`${hit.target.bookID}.${hit.target.chapter}.${hit.target.verse}`}>
                  <Button
                    variant="result"
                    type="button"
                    onClick={() => onOpen(hit.target)}
                    aria-label={`${hit.reference}. ${hit.excerpt}`}
                  >
                    <strong>{hit.reference}</strong>
                    <span>{hit.excerpt}</span>
                  </Button>
                </li>
              ))}
            </ol>
          ) : null}
        </div>
      ) : null}
    </section>
  );
}
