import React, { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2 } from 'lucide-react';
import { LOADING_MESSAGES } from '../constants';

interface LoadingViewProps {
  previewUrl: string | null;
}

export const LoadingView: React.FC<LoadingViewProps> = ({ previewUrl }) => {
  const [messageIndex, setMessageIndex] = useState(0);

  useEffect(() => {
    const interval = setInterval(() => {
      setMessageIndex((prev) => (prev + 1) % LOADING_MESSAGES.length);
    }, 2200);
    return () => clearInterval(interval);
  }, []);

  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -8 }}
      transition={{ duration: 0.25, ease: 'easeOut' }}
      className="space-y-4"
      aria-busy="true"
      aria-live="polite"
    >
      {/* Photo preview & animated status */}
      <section className="rounded-2xl bg-white p-4 shadow-sm border border-[#DCFCE7] space-y-4">
        {previewUrl && (
          <div className="relative overflow-hidden rounded-xl bg-[#F3F4F6] aspect-[4/3] w-full">
            <img
              src={previewUrl}
              alt="Foto sampah yang sedang dianalisis"
              className="w-full h-full object-cover opacity-90"
            />
            <div className="absolute inset-0 bg-gradient-to-t from-[#14532D]/40 via-transparent to-transparent" />
            <div className="absolute bottom-3 left-3 right-3 flex items-center gap-2 rounded-xl bg-white/95 px-3.5 py-2.5 shadow-sm">
              <Loader2 className="w-4 h-4 text-[#16A34A] animate-spin shrink-0" aria-hidden="true" />
              <span className="text-sm font-semibold text-[#14532D]">
                {LOADING_MESSAGES[messageIndex]}
              </span>
            </div>
          </div>
        )}

        {!previewUrl && (
          <div className="flex items-center justify-center gap-2.5 py-6 text-[#14532D]">
            <Loader2 className="w-5 h-5 text-[#16A34A] animate-spin" aria-hidden="true" />
            <span className="text-sm font-semibold">{LOADING_MESSAGES[messageIndex]}</span>
          </div>
        )}

        {/* Skeleton badge & title */}
        <div className="space-y-2.5 animate-pulse">
          <div className="h-7 w-32 rounded-full bg-[#DCFCE7]" />
          <div className="h-6 w-3/4 rounded-lg bg-[#E5E7EB]" />
          <div className="h-4 w-1/3 rounded-lg bg-[#F3F4F6]" />
        </div>
      </section>

      {/* Skeleton disposal card */}
      <section className="rounded-2xl bg-white p-4 shadow-sm border border-[#E5E7EB] space-y-3 animate-pulse">
        <div className="h-5 w-36 rounded-lg bg-[#E5E7EB]" />
        <div className="space-y-2.5">
          <div className="flex items-center gap-3">
            <div className="w-6 h-6 rounded-full bg-[#DCFCE7] shrink-0" />
            <div className="h-4 w-full rounded bg-[#F3F4F6]" />
          </div>
          <div className="flex items-center gap-3">
            <div className="w-6 h-6 rounded-full bg-[#DCFCE7] shrink-0" />
            <div className="h-4 w-5/6 rounded bg-[#F3F4F6]" />
          </div>
          <div className="flex items-center gap-3">
            <div className="w-6 h-6 rounded-full bg-[#DCFCE7] shrink-0" />
            <div className="h-4 w-2/3 rounded bg-[#F3F4F6]" />
          </div>
        </div>
      </section>

      {/* Skeleton fact card */}
      <section className="rounded-2xl bg-white p-4 shadow-sm border border-[#E5E7EB] space-y-2.5 animate-pulse">
        <div className="h-5 w-32 rounded-lg bg-[#E5E7EB]" />
        <div className="h-4 w-full rounded bg-[#F3F4F6]" />
        <div className="h-4 w-4/5 rounded bg-[#F3F4F6]" />
      </section>
    </motion.div>
  );
};
