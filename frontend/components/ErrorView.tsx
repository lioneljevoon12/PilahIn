import React from 'react';
import { motion } from 'framer-motion';
import { AlertCircle, ArrowLeft, RefreshCw, Terminal, WifiOff } from 'lucide-react';
import { AppErrorState } from '../types';
import { EarthLeafIllustration } from './Illustrations';

interface ErrorViewProps {
  error: AppErrorState;
  onRetry: () => void;
  onGoHome: () => void;
}

export const ErrorView: React.FC<ErrorViewProps> = ({ error, onRetry, onGoHome }) => {
  const isOffline = error.kind === 'offline';

  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -8 }}
      transition={{ duration: 0.25, ease: 'easeOut' }}
      role="alert"
      className="rounded-2xl bg-white p-5 shadow-sm border border-[#FECACA] text-center space-y-4"
    >
      <div className="relative inline-block">
        <EarthLeafIllustration className="w-20 h-20 mx-auto opacity-95" />
        <span className="absolute -bottom-1 -right-1 w-8 h-8 rounded-full bg-[#FEF2F2] border-2 border-white text-[#DC2626] flex items-center justify-center shadow-sm">
          {isOffline ? (
            <WifiOff className="w-4 h-4" aria-hidden="true" />
          ) : (
            <AlertCircle className="w-4 h-4" aria-hidden="true" />
          )}
        </span>
      </div>

      <div className="space-y-1">
        <h1 className="text-lg font-extrabold text-[#1F2937]">{error.title}</h1>
        <p className="text-sm text-[#4B5563] leading-relaxed">{error.message}</p>
      </div>

      {/* Temporary technical error detail for debugging backend/API issues */}
      {error.detail && (
        <div className="rounded-xl bg-[#FEF2F2] border border-[#FECACA] p-3 text-left space-y-1">
          <div className="flex items-center gap-1.5 text-[11px] font-bold text-[#991B1B] uppercase tracking-wide">
            <Terminal className="w-3.5 h-3.5 shrink-0" aria-hidden="true" />
            <span>Detail Error Teknis:</span>
          </div>
          <p className="text-xs font-mono text-[#7F1D1D] break-all leading-relaxed max-h-28 overflow-y-auto select-all">
            {error.detail}
          </p>
        </div>
      )}

      <div className="pt-1 space-y-2.5">
        <button
          type="button"
          onClick={error.canRetryCurrentImage ? onRetry : onGoHome}
          className="w-full min-h-[52px] flex items-center justify-center gap-2 rounded-2xl bg-[#16A34A] px-5 py-3 text-base font-bold text-white shadow-sm transition-all duration-200 hover:bg-[#15803D] active:scale-[0.99] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2"
        >
          <RefreshCw className="w-5 h-5 shrink-0" aria-hidden="true" />
          <span>Coba Lagi</span>
        </button>

        {error.canRetryCurrentImage && (
          <button
            type="button"
            onClick={onGoHome}
            className="w-full min-h-[48px] flex items-center justify-center gap-2 rounded-2xl border border-[#D1D5DB] bg-white px-5 py-2.5 text-sm font-semibold text-[#374151] transition-colors hover:bg-[#F9FAFB] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#16A34A] focus-visible:ring-offset-2"
          >
            <ArrowLeft className="w-4 h-4 shrink-0" aria-hidden="true" />
            <span>Pilih Foto Lain</span>
          </button>
        )}
      </div>
    </motion.div>
  );
};
