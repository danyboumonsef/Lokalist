// The Lokalist logo: the pin-and-spark mark and the name.
// The shapes are the ones in public/logo_horizontal.svg, written here as SVG elements (instead of an
// <img>) so that CSS can animate the parts: the name draws itself, the spark twinkles, the pin hops.
export default function Logo() {
  return (
    <a className="logo" href="#/" aria-label="Lokalist, back to today's events">
      <svg className="logo-mark" viewBox="44 6 492 492" aria-hidden="true">
        <path
          className="logo-pin"
          fill="#FF3D8B"
          fillRule="evenodd"
          d="M247.98 462.52Q256 474 264.02 462.52L378.98 297.88A150 150 0 1 0 133.02 297.88ZM256 126Q273.2 194.8 342 212Q273.2 229.2 256 298Q238.8 229.2 170 212Q238.8 194.8 256 126Z"
        />
        <path className="logo-spark" fill="#4FD8E8" d="M424 30Q434 70 474 80Q434 90 424 130Q414 90 374 80Q414 70 424 30Z" />
      </svg>

      <svg className="logo-word" viewBox="-10 -172 698 184" aria-hidden="true">
        {/* pathLength="1" lets the CSS treat the whole line as length 1, whatever its real length */}
        <path
          className="logo-letters"
          pathLength="1"
          d="M0 -150V-26Q0 0 26 0M56 -50a50 50 0 1 0 100 0a50 50 0 1 0 -100 0ZM196 -150V0M246 -100L198 -42L250 0M280 -50a50 50 0 1 0 100 0a50 50 0 1 0 -100 0ZM380 -100V0M432 -150V-26Q432 0 458 0M492 -100V0M585.06 -90.39A28 25 0 1 0 563 -50A31 25 0 1 1 538.57 -9.61M648 -138V-26Q648 0 674 0M624 -100H678"
        />
        <path className="logo-spark" fill="#4FD8E8" d="M492 -160Q495.6 -145.6 510 -142Q495.6 -138.4 492 -124Q488.4 -138.4 474 -142Q488.4 -145.6 492 -160Z" />
      </svg>
    </a>
  );
}
