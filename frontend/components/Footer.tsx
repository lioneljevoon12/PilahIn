import React from 'react';
import { ShieldCheck } from 'lucide-react';

export const Footer: React.FC = () => {
  return (
    <footer className="mt-auto pt-8 pb-6 px-4 text-center space-y-2">
      <div className="inline-flex flex-wrap items-center justify-center gap-x-2 gap-y-1 text-xs font-medium text-[#15803D]">
        <span className="inline-flex items-center gap-1">
          <ShieldCheck className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
          Foto tidak disimpan
        </span>
        <span aria-hidden="true" className="text-[#86EFAC]">•</span>
        <span>Mendukung SDG 11 &amp; 12</span>
      </div>
      <p className="text-xs text-[#6B7280]">PilahIn · Pilah sampah dari satu foto</p>
    </footer>
  );
};
