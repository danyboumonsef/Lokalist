// A picture, a title and a line of text, for when there is nothing to list or something went wrong.
// picture is a file name in public/illustrations (without .svg).
// children is optional: a button or a link shown under the text.
export default function EmptyState({ picture, title, text, children }) {
  return (
    <div className="empty rise">
      <img src={`/illustrations/${picture}.svg`} alt="" />
      <h2>{title}</h2>
      {text && <p className="muted">{text}</p>}
      {children}
    </div>
  );
}
