import React from 'react';
import { HelpCircle, Leaf, Recycle, Trash2, TriangleAlert } from 'lucide-react';
import { WasteCategory } from '../types';

interface CategoryIconProps {
  category: WasteCategory;
  className?: string;
}

export const CategoryIcon: React.FC<CategoryIconProps> = ({
  category,
  className = 'w-5 h-5',
}) => {
  switch (category) {
    case WasteCategory.ORGANIK:
      return <Leaf className={className} aria-hidden="true" />;
    case WasteCategory.ANORGANIK:
      return <Recycle className={className} aria-hidden="true" />;
    case WasteCategory.B3:
      return <TriangleAlert className={className} aria-hidden="true" />;
    case WasteCategory.RESIDU:
      return <Trash2 className={className} aria-hidden="true" />;
    case WasteCategory.TIDAK_YAKIN:
    default:
      return <HelpCircle className={className} aria-hidden="true" />;
  }
};
