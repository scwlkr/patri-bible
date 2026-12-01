import { Button } from "../components/ui/button.ts";
import type { FixturePassage, FixturePassageTarget } from "../fixture-reader.ts";

export function ReaderAside({
  passage,
  onNavigate,
}: {
  passage: FixturePassage;
  onNavigate: (target: FixturePassageTarget) => void;
}) {
  const isJohnEleven = passage.target.bookID === "JHN" && passage.target.chapter === 11;
  const relatedSuggestions = [
    { target: { bookID: "JHN", chapter: 10, verse: 11 }, label: "John 10:11", description: "Jesus the Good Shepherd" },
    { target: { bookID: "JHN", chapter: 14, verse: 1, endVerse: 4 }, label: "John 14:1–4", description: "Many rooms in the Father’s house" },
    { target: { bookID: "ROM", chapter: 8, verse: 23 }, label: "Romans 8:23", description: "Our hope in resurrection" },
    { target: { bookID: "1TH", chapter: 4, verse: 13, endVerse: 18 }, label: "1 Thessalonians 4:13–18", description: "The hope of those who have died" },
  ];
  const availableRelated = relatedSuggestions.filter(({ target }) => {
    const book = passage.navigation.testaments.flatMap(({ books }) => books).find(({ id }) => id === target.bookID);
    const chapter = book?.chapters.find(({ number }) => number === target.chapter);
    return chapter?.verses.includes(target.verse)
      && (target.endVerse === undefined || chapter.verses.includes(target.endVerse));
  });
  const suggestions = availableRelated.length > 0 ? availableRelated : passage.navigation.testaments
    .flatMap(({ books }) => books)
    .filter(({ id }) => id !== passage.target.bookID)
    .slice(0, 4)
    .map((book) => ({
      target: { bookID: book.id, chapter: book.chapters[0]!.number },
      label: `${book.name} ${book.chapters[0]!.number}`,
      description: "Open chapter",
    }));
  return (
    <aside className="reader-aside" aria-label="Passage tools and suggestions">
      <section className="rail-card related-card" aria-labelledby="related-card-title">
        <h2 id="related-card-title"><span className="small-book-mark" aria-hidden="true">▥</span>{isJohnEleven && availableRelated.length > 0 ? "Related Passages" : "Explore Scripture"}</h2>
        <ul>
          {suggestions.map((suggestion) => (
            <li key={suggestion.label}>
              <Button variant="plain" type="button" onClick={() => onNavigate(suggestion.target)}>
                <strong>{suggestion.label}</strong>
                <span>{suggestion.description}</span>
              </Button>
            </li>
          ))}
        </ul>
      </section>
      <div className="rail-quote">
        <blockquote>“{passage.verses[0]?.text}”</blockquote>
        <span className="quote-rule" />
        <p>{passage.reference}</p>
      </div>
    </aside>
  );
}
