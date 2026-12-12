import React from 'react';

export const PilahInLogo: React.FC<{ className?: string }> = ({ className = 'w-9 h-9' }) => (
  <svg
    viewBox="0 0 40 40"
    fill="none"
    xmlns="http://www.w3.org/2000/svg"
    className={className}
    aria-hidden="true"
  >
    <rect width="40" height="40" rx="12" fill="#16A34A" />
    <path
      d="M28.5 11.5C21.5 11.5 14.5 15 12.5 22.5C11.8 25 12.5 27.5 14.2 29C17.2 28.5 20.5 27.2 23 24.5C26.5 20.8 28.2 16 28.5 11.5Z"
      fill="#DCFCE7"
    />
    <path
      d="M12.5 29.5C15.5 25 19.5 20.8 24.5 17"
      stroke="#14532D"
      strokeWidth="2.4"
      strokeLinecap="round"
    />
    <circle cx="14" cy="14" r="2.2" fill="#86EFAC" />
  </svg>
);

export const HeroBinsIllustration: React.FC<{ className?: string }> = ({
  className = 'w-full max-w-[272px] h-auto mx-auto',
}) => (
  <svg
    viewBox="0 0 280 156"
    fill="none"
    xmlns="http://www.w3.org/2000/svg"
    className={className}
    role="img"
    aria-label="Ilustrasi tiga tempat sampah pemilahan: organik hijau, anorganik biru, dan B3 oranye"
  >
    {/* Soft eco background blob */}
    <ellipse cx="140" cy="136" rx="116" ry="12" fill="#DCFCE7" />
    <circle cx="44" cy="36" r="18" fill="#DCFCE7" opacity="0.8" />
    <circle cx="242" cy="48" r="14" fill="#DBEAFE" opacity="0.8" />
    <circle cx="220" cy="22" r="7" fill="#FFEDD5" />

    {/* Floating decorative leaves & sparkles */}
    <path
      d="M52 24C46 24 41 28 41 34C47 34 52 30 52 24Z"
      fill="#22C55E"
    />
    <path
      d="M236 28L238 33L243 35L238 37L236 42L234 37L229 35L234 33L236 28Z"
      fill="#3B82F6"
      opacity="0.7"
    />
    <circle cx="72" cy="18" r="3" fill="#16A34A" opacity="0.5" />

    {/* Left Bin: ORGANIK (#22C55E) */}
    <g>
      {/* Lid */}
      <rect x="28" y="54" width="60" height="10" rx="5" fill="#15803D" />
      <rect x="49" y="48" width="18" height="7" rx="3.5" fill="#15803D" />
      {/* Body */}
      <path
        d="M34 64H82L78 130C77.7 133.5 74.8 136 71.3 136H44.7C41.2 136 38.3 133.5 38 130L34 64Z"
        fill="#22C55E"
      />
      {/* Highlight */}
      <path d="M40 70H45L47.5 128H43L40 70Z" fill="#4ADE80" opacity="0.55" />
      {/* White badge & leaf icon */}
      <circle cx="58" cy="99" r="14" fill="#FFFFFF" opacity="0.95" />
      <path
        d="M64 93C59 93 54.5 95.8 53.3 100.8C52.9 102.3 53.5 103.8 54.6 104.7C57 104.3 59.5 103.2 61.3 101.2C63.4 98.8 64 96 64 93Z"
        fill="#16A34A"
      />
      <path
        d="M53.5 105.5C55.8 102.5 58.3 99.8 61.5 97.3"
        stroke="#DCFCE7"
        strokeWidth="1.6"
        strokeLinecap="round"
      />
    </g>

    {/* Center Bin (Taller): ANORGANIK (#3B82F6) */}
    <g>
      {/* Lid */}
      <rect x="106" y="40" width="68" height="11" rx="5.5" fill="#1D4ED8" />
      <rect x="129" y="33" width="22" height="8" rx="4" fill="#1D4ED8" />
      {/* Body */}
      <path
        d="M112 51H168L163.5 130C163.2 133.5 160.3 136 156.8 136H123.2C119.7 136 116.8 133.5 116.5 130L112 51Z"
        fill="#3B82F6"
      />
      {/* Highlight */}
      <path d="M118.5 58H124L126.8 128H121.8L118.5 58Z" fill="#60A5FA" opacity="0.55" />
      {/* White badge & recycle symbol */}
      <circle cx="140" cy="93" r="16" fill="#FFFFFF" opacity="0.95" />
      <path
        d="M135.5 88L140 83.5L144.5 88M145.8 94.5L148 98.5H142.8M134.2 94.5L132 98.5H137.2"
        stroke="#2563EB"
        strokeWidth="2.3"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path
        d="M140 84.5L145 93M146.5 98.5H136.5M133.5 96L137.5 88.5"
        stroke="#2563EB"
        strokeWidth="2.1"
        strokeLinecap="round"
      />
    </g>

    {/* Right Bin: B3 (#F97316) */}
    <g>
      {/* Lid */}
      <rect x="192" y="54" width="60" height="10" rx="5" fill="#C2410C" />
      <rect x="213" y="48" width="18" height="7" rx="3.5" fill="#C2410C" />
      {/* Body */}
      <path
        d="M198 64H246L242 130C241.7 133.5 238.8 136 235.3 136H208.7C205.2 136 202.3 133.5 202 130L198 64Z"
        fill="#F97316"
      />
      {/* Highlight */}
      <path d="M204 70H209L211.5 128H207L204 70Z" fill="#FB923C" opacity="0.55" />
      {/* White badge & warning triangle */}
      <circle cx="222" cy="99" r="14" fill="#FFFFFF" opacity="0.95" />
      <path
        d="M222 90.5L229.5 104.5H214.5L222 90.5Z"
        fill="#F97316"
      />
      <rect x="221" y="95.5" width="2" height="4.8" rx="1" fill="#FFFFFF" />
      <circle cx="222" cy="102.2" r="1.1" fill="#FFFFFF" />
    </g>
  </svg>
);

export const EarthLeafIllustration: React.FC<{ className?: string }> = ({
  className = 'w-24 h-24 mx-auto',
}) => (
  <svg
    viewBox="0 0 120 120"
    fill="none"
    xmlns="http://www.w3.org/2000/svg"
    className={className}
    role="img"
    aria-label="Ilustrasi bumi hijau dan daun"
  >
    <circle cx="60" cy="64" r="44" fill="#DCFCE7" />
    <circle cx="60" cy="64" r="34" fill="#3B82F6" opacity="0.2" />
    <circle cx="60" cy="64" r="30" fill="#60A5FA" />
    {/* Continents */}
    <path
      d="M42 54C46 49 54 49 57 54C59 58 55 63 57 67C59 71 54 78 48 76C42 74 37 61 42 54Z"
      fill="#22C55E"
    />
    <path
      d="M66 47C71 45 78 48 80 54C82 59 78 65 73 66C68 67 65 62 66 57C67 53 63 49 66 47Z"
      fill="#22C55E"
    />
    <path
      d="M68 74C72 71 78 73 79 77C80 81 74 85 70 83C66 81 65 76 68 74Z"
      fill="#16A34A"
    />
    {/* Sprouting leaf on top */}
    <path
      d="M60 34V22"
      stroke="#14532D"
      strokeWidth="3"
      strokeLinecap="round"
    />
    <path
      d="M60 24C60 15 68 10 76 11C76 19 70 25 60 24Z"
      fill="#16A34A"
    />
    <path
      d="M60 27C60 19 52 15 45 16C45 23 51 28 60 27Z"
      fill="#4ADE80"
    />
  </svg>
);
