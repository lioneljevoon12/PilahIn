import React from 'react';
import { PilahInLogo } from './Illustrations';

interface HeaderProps {
  onGoHome: () => void;
  disabled?: boolean;
}

export const Header: React.FC<HeaderProps> = ({ onGoHome, disabled = false }) => {
  return (
    <header className="w-full pt-5 pb-3 px-4">
      <div className="flex items-center justify-between">
        <button
          type="button"
          onClick={onGoHome}
          disabled={disabled}
          aria-label="Kembali ke beranda PilahIn"
          className="group flex items-center gap-3 rounded-2xl py-1 pr-2 text-left transition-opacity focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2 disabled:cursor-default disabled:opacity-90"
        >
          <PilahInLogo className="w-10 h-10 shrink-0 shadow-sm rounded-xl transition-transform duration-200 group-hover:scale-105" />
          <div>
            <span className="block text-xl font-extrabold tracking-tight text-[#14532D] leading-none">
              PilahIn
            </span>
            <span className="mt-1 block text-xs font-medium text-[#15803D]">
              Foto, pilah, selamatkan bumi
            </span>
          </div>
        </button>
      </div>
    </header>
  );
};
