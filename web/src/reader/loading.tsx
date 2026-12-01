function Skeleton({ width, className = "" }: { width?: string; className?: string }) {
  return <span className={`reader-skeleton ${className}`} style={{ width }} />;
}

const bookWidths = [74, 61, 82, 68, 57, 77, 65, 84, 58];
const verseWidths = [[98, 100, 65], [100, 80], [96, 100, 58], [100, 94, 72], [92, 100, 54], [100, 82], [100, 96, 67]];

export function ReaderLoading() {
  return (
    <div className="reader reader-loading loading-state">
      <header className="site-header site-header--reader reader-loading-header" aria-hidden="true">
        <div className="site-header-brand">
          <Skeleton width="38px" className="reader-loading-menu" />
          <Skeleton width="26px" className="reader-loading-brand-icon" />
          <Skeleton width="144px" className="reader-loading-brand-name" />
        </div>
        <div className="site-navigation">
          {[36, 36, 30, 52].map((width, index) => <Skeleton key={index} width={`${width}px`} className="reader-loading-nav" />)}
        </div>
        <div className="header-search reader-skeleton" />
      </header>
      <div className="reader-grid">
        <div className="reader-loading-sidebar" aria-hidden="true">
          {[0, 1].map((section) => (
            <div key={section}>
              {section === 1 ? <div className="reader-loading-sidebar-divider" /> : null}
              <Skeleton width="90px" className="reader-loading-sidebar-kicker" />
              {bookWidths.map((width, index) => <Skeleton key={index} width={`${width}%`} />)}
            </div>
          ))}
        </div>
        <main className="reader-loading-main" aria-label="Loading Scripture" aria-busy="true">
          <div className="reader-loading-toolbar" aria-hidden="true">
            <div className="reader-loading-controls">
              {[0, 1, 2].map((index) => <div key={index} className="reader-loading-control"><Skeleton /></div>)}
            </div>
            <div className="reader-loading-tools">
              <Skeleton className="reader-loading-tool" />
              <Skeleton className="reader-loading-tool" />
            </div>
          </div>
          <div className="reader-loading-article" aria-hidden="true">
            <div className="reader-loading-heading">
              <Skeleton width="min(62%, 248px)" className="reader-loading-title" />
              <Skeleton width="146px" className="reader-loading-edition" />
              <span className="passage-divider"><span className="divider-mark" /></span>
            </div>
            <div className="reader-loading-verses">
              {verseWidths.map((widths, index) => (
                <div key={index} className="reader-loading-verse">
                  <Skeleton width="8px" className="reader-loading-verse-number" />
                  <div className="reader-loading-lines">
                    {widths.map((width, line) => <Skeleton key={line} width={`${width}%`} />)}
                  </div>
                </div>
              ))}
            </div>
          </div>
        </main>
        <div className="reader-loading-aside" aria-hidden="true">
          {[[100, 84, 66], [90, 100, 72]].map((widths, index) => (
            <div key={index} className="reader-loading-card">
              <Skeleton width="55%" />
              {widths.map((width, line) => <Skeleton key={line} width={`${width}%`} />)}
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
