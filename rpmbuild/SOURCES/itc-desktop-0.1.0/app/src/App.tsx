import { useState, useEffect, useCallback, useRef } from "react";
import {
  ChevronLeft,
  ChevronRight,
  RotateCw,
  Home,
  ShieldCheck,
  ShieldAlert,
  Minus,
  Square,
  Copy,
  X,
  Lock,
  Globe,
  Cookie,
  Monitor,
  CheckCircle2,
  Ban,
  Search,
  TrendingUp,
  Loader2,
  Sparkles,
  ArrowUpRight,
  Eye,
  EyeOff,
  AlertTriangle,
  Check,
  Sun,
  Moon,
  Bookmark,
  BookmarkCheck,
  Trash2,
  Plus,
  Volume2,
  VolumeX,
  ZapOff
} from "lucide-react";
import "./App.css";

interface ItcCountry {
  name: string;
  isO2: string;
}

interface ItcModel {
  id: number;
  name: string;
  birthdate?: string;
  ethnicity?: string;
  ethnicityId?: number;
  height?: number;
  weight?: number;
  countries?: ItcCountry[];
}

interface ItcCollectionModelRef {
  id: number;
  age?: number;
}

interface ItcCollection {
  id: number;
  title: string;
  active?: boolean;
  shootDate?: string;
  shootLocation?: string;
  regionId?: number;
  releaseDate?: string;
  picTotal?: number;
  clipMinutesTotal?: number;
  clipTotal?: number;
  models?: ItcCollectionModelRef[];
}

interface ItcClipCategory {
  id: number;
  name: string;
}

interface ItcRegion {
  id: number;
  name: string;
}

interface ItcClipSearchCollection {
  id?: number;
  title: string;
  clips?: Array<{
    id?: number;
    number?: number;
    description?: string;
    length?: string;
    quality?: number;
  }>;
}

interface ItcClipSearchResponse {
  collections?: ItcClipSearchCollection[];
  pages?: number;
}

interface SearchSuggestionItem {
  id: string;
  type: "collection" | "model" | "category" | "region" | "clip" | "keyword";
  title: string;
  subtitle: string;
  targetUrl: string;
  categoryId?: number;
  searchText?: string;
}

const ITC_API_BASE = "https://api.inthecrack.com";

const DEFAULT_FALLBACK_SUGGESTIONS: SearchSuggestionItem[] = [
  {
    id: "fallback-col-2086",
    type: "collection",
    title: "Kimmy Kimm",
    subtitle: "Collection #2086 • 197 pics • 4 clips (33m) • Tulum, Mexico",
    targetUrl: "https://inthecrack.com/collection/2086"
  },
  {
    id: "fallback-col-2085",
    type: "collection",
    title: "Penelope Snaps",
    subtitle: "Collection #2085 • 128 pics • 3 clips (41m) • Tamarindo, Costa Rica",
    targetUrl: "https://inthecrack.com/collection/2085"
  },
  {
    id: "fallback-model-295",
    type: "model",
    title: "Aaliyah Love",
    subtitle: "Model #295 • UNITED STATES • 157cm",
    targetUrl: "https://inthecrack.com/modelcollections/295"
  },
  {
    id: "fallback-cat-32",
    type: "category",
    title: "inthecrack favorites",
    subtitle: "Clip Category #32 • Search recommended clips",
    targetUrl: "https://inthecrack.com/search",
    categoryId: 32,
    searchText: ""
  }
];

async function fetchItcApi<T>(endpoint: string, init?: RequestInit): Promise<T | null> {
  const cleanEndpoint = endpoint.replace(/^\/+/, "");
  const candidateUrls = [
    `/api/site-search/${cleanEndpoint}`,
    `${ITC_API_BASE}/${cleanEndpoint}`
  ];

  for (const url of candidateUrls) {
    try {
      const response = await fetch(url, {
        ...init,
        headers: {
          Accept: "application/json",
          ...(init?.headers || {})
        }
      });
      if (response.ok) {
        return (await response.json()) as T;
      }
    } catch {
      // Try next candidate URL
    }
  }
  return null;
}

// Safely detect if running inside actual Tauri Desktop container
const isTauriAvailable = (): boolean => {
  return typeof window !== "undefined" && ("__TAURI_INTERNALS__" in window || "__TAURI__" in window);
};

export default function App() {
  const [isTauri, setIsTauri] = useState<boolean>(false);
  const [currentUrl, setCurrentUrl] = useState<string>("https://inthecrack.com/");
  const [urlInput, setUrlInput] = useState<string>("https://inthecrack.com/");
  const [searchQuery, setSearchQuery] = useState<string>("");
  const [selectedCategoryId, setSelectedCategoryId] = useState<number>(0);
  const [apiCollections, setApiCollections] = useState<ItcCollection[]>([]);
  const [apiModels, setApiModels] = useState<ItcModel[]>([]);
  const [apiCategories, setApiCategories] = useState<ItcClipCategory[]>([]);
  const [apiRegions, setApiRegions] = useState<ItcRegion[]>([]);
  const [apiConnected, setApiConnected] = useState<boolean>(false);
  const [suggestions, setSuggestions] = useState<SearchSuggestionItem[]>(DEFAULT_FALLBACK_SUGGESTIONS);
  const [isFetchingSuggestions, setIsFetchingSuggestions] = useState<boolean>(false);
  const [showSuggestions, setShowSuggestions] = useState<boolean>(false);
  const [activeSuggestionIndex, setActiveSuggestionIndex] = useState<number>(-1);
  const searchContainerRef = useRef<HTMLDivElement>(null);

  // Load live catalog from https://api.inthecrack.com/ (Collection, Model, Clip/categories, Region)
  useEffect(() => {
    let isMounted = true;

    const loadCatalogFromApi = async () => {
      setIsFetchingSuggestions(true);
      try {
        const cachedCols = sessionStorage.getItem("itc_api_collections");
        const cachedModels = sessionStorage.getItem("itc_api_models");
        const cachedCats = sessionStorage.getItem("itc_api_categories");
        const cachedRegs = sessionStorage.getItem("itc_api_regions");

        if (cachedCols && cachedModels && cachedCats) {
          const cols = JSON.parse(cachedCols) as ItcCollection[];
          const models = JSON.parse(cachedModels) as ItcModel[];
          const cats = JSON.parse(cachedCats) as ItcClipCategory[];
          const regs = cachedRegs ? (JSON.parse(cachedRegs) as ItcRegion[]) : [];
          if (isMounted && cols.length > 0) {
            setApiCollections(cols);
            setApiModels(models);
            setApiCategories(cats);
            setApiRegions(regs);
            setApiConnected(true);
            setIsFetchingSuggestions(false);
            return;
          }
        }

        const [colsData, modelsData, catsData, regsData] = await Promise.all([
          fetchItcApi<ItcCollection[]>("Collection"),
          fetchItcApi<ItcModel[]>("Model"),
          fetchItcApi<ItcClipCategory[]>("Clip/categories"),
          fetchItcApi<ItcRegion[]>("Region")
        ]);

        if (!isMounted) return;

        const validCols = Array.isArray(colsData) ? colsData.filter((c) => c && c.active !== false) : [];
        const validModels = Array.isArray(modelsData) ? modelsData : [];
        const validCats = Array.isArray(catsData)
          ? [...catsData].sort((a, b) => a.name.localeCompare(b.name))
          : [];
        const validRegs = Array.isArray(regsData) ? regsData : [];

        if (validCols.length > 0 || validModels.length > 0 || validCats.length > 0) {
          setApiCollections(validCols);
          setApiModels(validModels);
          setApiCategories(validCats);
          setApiRegions(validRegs);
          setApiConnected(true);

          try {
            if (validCols.length > 0) sessionStorage.setItem("itc_api_collections", JSON.stringify(validCols));
            if (validModels.length > 0) sessionStorage.setItem("itc_api_models", JSON.stringify(validModels));
            if (validCats.length > 0) sessionStorage.setItem("itc_api_categories", JSON.stringify(validCats));
            if (validRegs.length > 0) sessionStorage.setItem("itc_api_regions", JSON.stringify(validRegs));
          } catch {
            // Ignore storage quota errors
          }
        }
      } finally {
        if (isMounted) {
          setIsFetchingSuggestions(false);
        }
      }
    };

    loadCatalogFromApi();
    return () => {
      isMounted = false;
    };
  }, []);

  // Build default suggestions from live api.inthecrack.com catalog when query is empty
  const buildDefaultApiSuggestions = useCallback((): SearchSuggestionItem[] => {
    const items: SearchSuggestionItem[] = [];

    if (selectedCategoryId > 0) {
      const cat = apiCategories.find((c) => c.id === selectedCategoryId);
      if (cat) {
        items.push({
          id: `cat-active-${cat.id}`,
          type: "category",
          title: `Search Category: ${cat.name}`,
          subtitle: `POST api.inthecrack.com/Clip/search • Category #${cat.id}`,
          targetUrl: "https://inthecrack.com/search",
          categoryId: cat.id,
          searchText: ""
        });
      }
    }

    apiCollections.slice(0, 4).forEach((col) => {
      const details = [
        `#${col.id}`,
        col.picTotal ? `${col.picTotal} pics` : null,
        col.clipTotal ? `${col.clipTotal} clips${col.clipMinutesTotal ? ` (${col.clipMinutesTotal}m)` : ""}` : null,
        col.shootLocation || null
      ]
        .filter(Boolean)
        .join(" • ");

      items.push({
        id: `col-${col.id}`,
        type: "collection",
        title: col.title,
        subtitle: details || `Collection #${col.id}`,
        targetUrl: `https://inthecrack.com/collection/${col.id}`
      });
    });

    apiModels.slice(0, 2).forEach((model) => {
      const country = model.countries && model.countries.length > 0 ? model.countries[0].name : null;
      const details = [
        `Model #${model.id}`,
        country,
        model.height ? `${model.height}cm` : null
      ]
        .filter(Boolean)
        .join(" • ");

      items.push({
        id: `model-${model.id}`,
        type: "model",
        title: model.name,
        subtitle: details,
        targetUrl: `https://inthecrack.com/modelcollections/${model.id}`
      });
    });

    return items.length > 0 ? items.slice(0, 6) : DEFAULT_FALLBACK_SUGGESTIONS;
  }, [apiCollections, apiModels, apiCategories, selectedCategoryId]);

  // Debounced search against https://api.inthecrack.com/ (POST Clip/search + live Collection, Model, Category & Region catalogs)
  useEffect(() => {
    const cleanQuery = searchQuery.trim();
    if (!cleanQuery) {
      setSuggestions(buildDefaultApiSuggestions());
      setIsFetchingSuggestions(false);
      return;
    }

    setIsFetchingSuggestions(true);
    const timer = setTimeout(async () => {
      try {
        const qLower = cleanQuery.toLowerCase();
        const matchedItems: SearchSuggestionItem[] = [];

        // 1. Live POST https://api.inthecrack.com/Clip/search (when query >= 2 chars or categoryId > 0)
        if (cleanQuery.length >= 2 || selectedCategoryId > 0) {
          const clipSearchData = await fetchItcApi<ItcClipSearchResponse>("Clip/search", {
            method: "POST",
            credentials: "include",
            headers: {
              "Content-Type": "application/json"
            },
            body: JSON.stringify({
              searchText: cleanQuery.length >= 2 ? cleanQuery : null,
              categoryId: selectedCategoryId,
              page: 1
            })
          });

          if (clipSearchData && Array.isArray(clipSearchData.collections)) {
            clipSearchData.collections.slice(0, 3).forEach((col, index) => {
              const clipCount = Array.isArray(col.clips) ? col.clips.length : 0;
              const colId = col.id;
              matchedItems.push({
                id: `clip-search-${colId ?? index}`,
                type: "clip",
                title: col.title,
                subtitle: `${clipCount} matching clip${clipCount === 1 ? "" : "s"} via api.inthecrack.com/Clip/search`,
                targetUrl: colId
                  ? `https://inthecrack.com/collection/${colId}`
                  : "https://inthecrack.com/search",
                categoryId: selectedCategoryId,
                searchText: cleanQuery
              });
            });
          }
        }

        // 2. Search live Models from GET https://api.inthecrack.com/Model
        const matchedModelIds = new Set<number>();
        const matchingModels = apiModels.filter((m) => {
          const nameMatch = m.name.toLowerCase().includes(qLower);
          const countryMatch = m.countries?.some((c) => c.name.toLowerCase().includes(qLower));
          if (nameMatch) matchedModelIds.add(m.id);
          return nameMatch || countryMatch;
        });

        matchingModels
          .sort((a, b) => {
            const aStarts = a.name.toLowerCase().startsWith(qLower) ? 0 : 1;
            const bStarts = b.name.toLowerCase().startsWith(qLower) ? 0 : 1;
            return aStarts - bStarts || a.name.localeCompare(b.name);
          })
          .slice(0, 3)
          .forEach((model) => {
            const country = model.countries && model.countries.length > 0 ? model.countries[0].name : null;
            const details = [
              `Model #${model.id}`,
              country,
              model.height ? `${model.height}cm` : null
            ]
              .filter(Boolean)
              .join(" • ");

            matchedItems.push({
              id: `model-${model.id}`,
              type: "model",
              title: model.name,
              subtitle: details,
              targetUrl: `https://inthecrack.com/modelcollections/${model.id}`
            });
          });

        // 3. Search live Collections from GET https://api.inthecrack.com/Collection
        const matchingCollections = apiCollections.filter((col) => {
          const titleMatch = col.title.toLowerCase().includes(qLower);
          const locMatch = col.shootLocation?.toLowerCase().includes(qLower) ?? false;
          const idMatch = String(col.id) === cleanQuery;
          const modelRefMatch = col.models?.some((mRef) => matchedModelIds.has(mRef.id)) ?? false;
          return titleMatch || locMatch || idMatch || modelRefMatch;
        });

        matchingCollections
          .sort((a, b) => {
            const aStarts = a.title.toLowerCase().startsWith(qLower) ? 0 : 1;
            const bStarts = b.title.toLowerCase().startsWith(qLower) ? 0 : 1;
            return aStarts - bStarts || b.id - a.id;
          })
          .slice(0, 4)
          .forEach((col) => {
            const details = [
              `#${col.id}`,
              col.picTotal ? `${col.picTotal} pics` : null,
              col.clipTotal ? `${col.clipTotal} clips${col.clipMinutesTotal ? ` (${col.clipMinutesTotal}m)` : ""}` : null,
              col.shootLocation || null
            ]
              .filter(Boolean)
              .join(" • ");

            matchedItems.push({
              id: `col-${col.id}`,
              type: "collection",
              title: col.title,
              subtitle: details || `Collection #${col.id}`,
              targetUrl: `https://inthecrack.com/collection/${col.id}`
            });
          });

        // 4. Search live Clip Categories from GET https://api.inthecrack.com/Clip/categories
        apiCategories
          .filter((cat) => cat.name.toLowerCase().includes(qLower))
          .slice(0, 2)
          .forEach((cat) => {
            matchedItems.push({
              id: `cat-${cat.id}`,
              type: "category",
              title: cat.name,
              subtitle: `Clip Category #${cat.id} • Search clips in this category`,
              targetUrl: "https://inthecrack.com/search",
              categoryId: cat.id,
              searchText: cleanQuery
            });
          });

        // 5. Search live Shoot Regions from GET https://api.inthecrack.com/Region
        apiRegions
          .filter((reg) => reg.name.toLowerCase().includes(qLower))
          .slice(0, 2)
          .forEach((reg) => {
            matchedItems.push({
              id: `region-${reg.id}`,
              type: "region",
              title: reg.name,
              subtitle: `Shoot Region #${reg.id} • Browse collections`,
              targetUrl: "https://inthecrack.com/collections"
            });
          });

        // 6. Always provide direct Clip/search action for the keyword
        const selectedCatName =
          selectedCategoryId > 0
            ? apiCategories.find((c) => c.id === selectedCategoryId)?.name
            : null;
        matchedItems.push({
          id: `keyword-search-${cleanQuery}`,
          type: "keyword",
          title: `Search clips for "${cleanQuery}"${selectedCatName ? ` in ${selectedCatName}` : ""}`,
          subtitle: "POST api.inthecrack.com/Clip/search • Open site search",
          targetUrl: "https://inthecrack.com/search",
          categoryId: selectedCategoryId,
          searchText: cleanQuery
        });

        setSuggestions(matchedItems.slice(0, 7));
      } catch {
        setSuggestions([
          {
            id: `keyword-fallback-${cleanQuery}`,
            type: "keyword",
            title: `Search clips for "${cleanQuery}"`,
            subtitle: "POST api.inthecrack.com/Clip/search • Open site search",
            targetUrl: "https://inthecrack.com/search",
            categoryId: selectedCategoryId,
            searchText: cleanQuery
          }
        ]);
      } finally {
        setIsFetchingSuggestions(false);
      }
    }, 220);

    return () => clearTimeout(timer);
  }, [searchQuery, selectedCategoryId, apiCollections, apiModels, apiCategories, apiRegions, buildDefaultApiSuggestions]);

  // Click outside to hide suggestion dropdown
  useEffect(() => {
    const handleClickOutside = (e: MouseEvent) => {
      if (
        searchContainerRef.current &&
        !searchContainerRef.current.contains(e.target as Node)
      ) {
        setShowSuggestions(false);
      }
    };
    document.addEventListener("mousedown", handleClickOutside);
    return () => document.removeEventListener("mousedown", handleClickOutside);
  }, []);

  const navigateContentUrl = useCallback(
    async (targetUrl: string) => {
      setCurrentUrl(targetUrl);
      setUrlInput(targetUrl);
      setIsIframeBlocked(false);
      if (isTauri) {
        try {
          const { invoke } = await import("@tauri-apps/api/core");
          await invoke("nav_to", { url: targetUrl });
          return;
        } catch (err) {
          console.warn("Tauri nav_to error:", err);
        }
      }
      setIframeKey((prev) => prev + 1);
    },
    [isTauri]
  );

  const navigateSiteClipSearch = useCallback(
    async (queryText: string | null, categoryId: number) => {
      const searchState = {
        searchText: queryText && queryText.trim().length > 0 ? queryText.trim() : null,
        categoryId: categoryId || 0,
        page: 1
      };
      try {
        sessionStorage.setItem("search", JSON.stringify(searchState));
      } catch {
        // Ignore storage error
      }

      const searchPageUrl = "https://inthecrack.com/search";
      setCurrentUrl(searchPageUrl);
      setUrlInput(searchPageUrl);
      setIsIframeBlocked(false);

      if (isTauri) {
        try {
          const { invoke } = await import("@tauri-apps/api/core");
          await invoke("nav_search", {
            searchText: searchState.searchText,
            categoryId: searchState.categoryId
          });
          return;
        } catch (err) {
          console.warn("Tauri nav_search error:", err);
        }
      }
      setIframeKey((prev) => prev + 1);
    },
    [isTauri]
  );

  const handleQuickSearch = (e: React.FormEvent) => {
    e.preventDefault();
    const query = searchQuery.trim();
    if (!query && selectedCategoryId === 0) return;

    setShowSuggestions(false);
    setActiveSuggestionIndex(-1);

    const exactCollection = apiCollections.find(
      (c) => c.title.toLowerCase() === query.toLowerCase() || String(c.id) === query
    );
    if (exactCollection && selectedCategoryId === 0) {
      navigateContentUrl(`https://inthecrack.com/collection/${exactCollection.id}`);
      return;
    }

    const exactModel = apiModels.find((m) => m.name.toLowerCase() === query.toLowerCase());
    if (exactModel && selectedCategoryId === 0) {
      navigateContentUrl(`https://inthecrack.com/modelcollections/${exactModel.id}`);
      return;
    }

    navigateSiteClipSearch(query || null, selectedCategoryId);
  };

  const handleSelectSuggestion = (item: SearchSuggestionItem) => {
    setSearchQuery(item.searchText !== undefined ? item.searchText : item.title);
    if (item.categoryId !== undefined) {
      setSelectedCategoryId(item.categoryId);
    }
    setShowSuggestions(false);
    setActiveSuggestionIndex(-1);

    if (item.type === "category" || item.type === "keyword" || (item.type === "clip" && item.targetUrl.endsWith("/search"))) {
      navigateSiteClipSearch(item.searchText ?? searchQuery.trim(), item.categoryId ?? selectedCategoryId);
    } else {
      navigateContentUrl(item.targetUrl);
    }
  };

  const handleSearchKeyDown = (e: React.KeyboardEvent<HTMLInputElement>) => {
    if (e.key === "ArrowDown") {
      e.preventDefault();
      setActiveSuggestionIndex((prev) => (prev < suggestions.length - 1 ? prev + 1 : 0));
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      setActiveSuggestionIndex((prev) => (prev > 0 ? prev - 1 : suggestions.length - 1));
    } else if (e.key === "Enter" && activeSuggestionIndex >= 0 && suggestions[activeSuggestionIndex]) {
      e.preventDefault();
      handleSelectSuggestion(suggestions[activeSuggestionIndex]);
    } else if (e.key === "Escape") {
      setShowSuggestions(false);
    }
  };

  // Age Gate Verification State
  const [isAgeVerified, setIsAgeVerified] = useState<boolean>(() => {
    return localStorage.getItem("itc_age_verified") === "true";
  });
  const [showAgeGateModal, setShowAgeGateModal] = useState<boolean>(() => {
    return localStorage.getItem("itc_age_verified") !== "true";
  });

  // Safety Blur Content Filter & Boss Key Panic State
  const [isSafetyBlurActive, setIsSafetyBlurActive] = useState<boolean>(() => {
    return localStorage.getItem("itc_safety_blur") === "true";
  });
  const [isMuted, setIsMuted] = useState<boolean>(() => {
    return localStorage.getItem("itc_muted") === "true";
  });
  const [isBossPanicActive, setIsBossPanicActive] = useState<boolean>(false);

  const syncContentPrivacyMode = useCallback(
    async (blurActive: boolean, muted: boolean) => {
      document.querySelectorAll<HTMLMediaElement>("video, audio").forEach((el) => {
        try {
          if (blurActive) el.pause();
          el.muted = muted;
        } catch {
          // Ignore media errors
        }
      });

      if (isTauri) {
        try {
          const { invoke } = await import("@tauri-apps/api/core");
          await invoke("set_content_privacy_mode", {
            active: blurActive,
            muted
          });
        } catch (err) {
          console.warn("Tauri set_content_privacy_mode error:", err);
        }
      }
    },
    [isTauri]
  );

  const handleConfirmAge = () => {
    setIsAgeVerified(true);
    setShowAgeGateModal(false);
    localStorage.setItem("itc_age_verified", "true");
  };

  const handleDeclineAge = () => {
    setIsAgeVerified(false);
    setShowAgeGateModal(true);
    localStorage.removeItem("itc_age_verified");
  };

  const toggleSafetyBlur = useCallback(() => {
    setIsSafetyBlurActive((prev) => {
      const next = !prev;
      localStorage.setItem("itc_safety_blur", String(next));
      if (!next) {
        setIsBossPanicActive(false);
        document.title = "ITC Desktop";
      }
      syncContentPrivacyMode(next, isMuted);
      return next;
    });
  }, [isMuted, syncContentPrivacyMode]);

  const toggleMute = useCallback(() => {
    setIsMuted((prev) => {
      const next = !prev;
      localStorage.setItem("itc_muted", String(next));
      syncContentPrivacyMode(isSafetyBlurActive, next);
      return next;
    });
  }, [isSafetyBlurActive, syncContentPrivacyMode]);

  const triggerBossKeyPanic = useCallback(async () => {
    setIsSafetyBlurActive(true);
    setIsMuted(true);
    setIsBossPanicActive(true);
    localStorage.setItem("itc_safety_blur", "true");
    localStorage.setItem("itc_muted", "true");

    setShowSuggestions(false);
    setShowBookmarksDrawer(false);
    setShowDomainLog(false);
    setShowSessionModal(false);
    document.title = "System Dashboard";

    document.querySelectorAll<HTMLMediaElement>("video, audio").forEach((el) => {
      try {
        el.pause();
        el.muted = true;
      } catch {
        // Ignore media errors
      }
    });

    if (isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("trigger_boss_key");
        return;
      } catch (err) {
        console.warn("Tauri trigger_boss_key error:", err);
      }
    }
  }, [isTauri]);

  const restoreFromBossPanic = useCallback(() => {
    setIsSafetyBlurActive(false);
    setIsMuted(false);
    setIsBossPanicActive(false);
    localStorage.setItem("itc_safety_blur", "false");
    localStorage.setItem("itc_muted", "false");
    document.title = "ITC Desktop";
    syncContentPrivacyMode(false, false);
  }, [syncContentPrivacyMode]);

  // Theme State ("dark" | "light")
  const [theme, setTheme] = useState<"dark" | "light">(() => {
    return (localStorage.getItem("itc_theme") as "dark" | "light") || "dark";
  });

  const toggleTheme = () => {
    setTheme((prev) => {
      const next = prev === "dark" ? "light" : "dark";
      localStorage.setItem("itc_theme", next);
      return next;
    });
  };

  // Bookmark State & Management Handlers
  const [bookmarks, setBookmarks] = useState<Array<{ id: string; title: string; url: string; addedAt: string }>>(() => {
    try {
      const stored = localStorage.getItem("itc_bookmarks");
      return stored ? JSON.parse(stored) : [
        { id: "b1", title: "Home Portal", url: "https://inthecrack.com/", addedAt: "Default" },
        { id: "b2", title: "Member Login", url: "https://inthecrack.com/members/", addedAt: "Default" },
        { id: "b3", title: "Tour & Gallery", url: "https://inthecrack.com/tour/", addedAt: "Default" }
      ];
    } catch {
      return [
        { id: "b1", title: "Home Portal", url: "https://inthecrack.com/", addedAt: "Default" },
        { id: "b2", title: "Member Login", url: "https://inthecrack.com/members/", addedAt: "Default" },
        { id: "b3", title: "Tour & Gallery", url: "https://inthecrack.com/tour/", addedAt: "Default" }
      ];
    }
  });
  const [showBookmarksDrawer, setShowBookmarksDrawer] = useState<boolean>(false);

  const isCurrentUrlBookmarked = bookmarks.some(
    (b) => b.url.toLowerCase() === currentUrl.toLowerCase()
  );

  const saveBookmarks = (items: Array<{ id: string; title: string; url: string; addedAt: string }>) => {
    setBookmarks(items);
    localStorage.setItem("itc_bookmarks", JSON.stringify(items));
  };

  const getBookmarkTitleFromUrl = (targetUrl: string): string => {
    try {
      const parsed = new URL(targetUrl);
      const pathSegments = parsed.pathname.split("/").filter(Boolean);
      if (pathSegments.length === 0) return "Home Portal";
      const lastSeg = pathSegments[pathSegments.length - 1];
      return lastSeg.replace(/[-_]/g, " ").replace(/\b\w/g, (l) => l.toUpperCase());
    } catch {
      return targetUrl;
    }
  };

  const toggleBookmarkCurrentUrl = () => {
    if (isCurrentUrlBookmarked) {
      const updated = bookmarks.filter((b) => b.url.toLowerCase() !== currentUrl.toLowerCase());
      saveBookmarks(updated);
    } else {
      const newBookmark = {
        id: "b_" + Date.now(),
        title: getBookmarkTitleFromUrl(currentUrl),
        url: currentUrl,
        addedAt: new Date().toLocaleDateString()
      };
      saveBookmarks([newBookmark, ...bookmarks]);
    }
  };

  const removeBookmark = (id: string) => {
    const updated = bookmarks.filter((b) => b.id !== id);
    saveBookmarks(updated);
  };

  const clearAllBookmarks = () => {
    saveBookmarks([]);
  };

  const handleNavigateBookmark = (targetUrl: string) => {
    setShowBookmarksDrawer(false);
    navigateContentUrl(targetUrl);
  };

  const [isMaximized, setIsMaximized] = useState<boolean>(false);
  const [isNavigating, setIsNavigating] = useState<boolean>(false);
  const [blockedAttempts, setBlockedAttempts] = useState<Array<{ url: string; timestamp: string }>>([]);
  const [showDomainLog, setShowDomainLog] = useState<boolean>(false);
  const [showSessionModal, setShowSessionModal] = useState<boolean>(false);
  const [iframeKey, setIframeKey] = useState<number>(0);
  const [isIframeBlocked, setIsIframeBlocked] = useState<boolean>(false);

  useEffect(() => {
    setIsTauri(isTauriAvailable());
  }, []);

  // Tauri IPC invocation helpers with safe browser fallback
  const handleNavBack = useCallback(async () => {
    if (isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("nav_back");
      } catch (err) {
        console.warn("Tauri nav_back error:", err);
      }
    } else {
      // Browser fallback simulation
      triggerIframeReload();
    }
  }, [isTauri]);

  const handleNavForward = useCallback(async () => {
    if (isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("nav_forward");
      } catch (err) {
        console.warn("Tauri nav_forward error:", err);
      }
    } else {
      triggerIframeReload();
    }
  }, [isTauri]);

  const handleNavReload = useCallback(async () => {
    setIsNavigating(true);
    if (isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("nav_reload");
      } catch (err) {
        console.warn("Tauri nav_reload error:", err);
      }
    } else {
      triggerIframeReload();
    }
    setTimeout(() => setIsNavigating(false), 600);
  }, [isTauri]);

  const handleNavHome = useCallback(async () => {
    setCurrentUrl("https://inthecrack.com/");
    setUrlInput("https://inthecrack.com/");
    setIsIframeBlocked(false);
    if (isTauri) {
      try {
        const { invoke } = await import("@tauri-apps/api/core");
        await invoke("nav_home");
      } catch (err) {
        console.warn("Tauri nav_home error:", err);
      }
    } else {
      triggerIframeReload();
    }
  }, [isTauri]);

  const triggerIframeReload = () => {
    setIframeKey((prev) => prev + 1);
  };

  // Window control IPC
  const handleMinimize = async () => {
    if (isTauri) {
      try {
        const { getCurrentWindow } = await import("@tauri-apps/api/window");
        await getCurrentWindow().minimize();
      } catch (err) {
        console.warn("Minimize error:", err);
      }
    }
  };

  const handleToggleMaximize = async () => {
    if (isTauri) {
      try {
        const { getCurrentWindow } = await import("@tauri-apps/api/window");
        await getCurrentWindow().toggleMaximize();
        setIsMaximized(!isMaximized);
      } catch (err) {
        console.warn("Maximize error:", err);
      }
    } else {
      setIsMaximized(!isMaximized);
    }
  };

  const handleClose = async () => {
    if (isTauri) {
      try {
        const { getCurrentWindow } = await import("@tauri-apps/api/window");
        await getCurrentWindow().close();
      } catch (err) {
        console.warn("Close error:", err);
      }
    } else {
      alert("Close window command triggered (Tauri native close in desktop build)");
    }
  };

  // Domain Isolation Guard validation logic
  const isAllowedDomain = (targetUrl: string): boolean => {
    try {
      const parsed = new URL(targetUrl.startsWith("http") ? targetUrl : `https://${targetUrl}`);
      const host = parsed.hostname.toLowerCase();
      return host === "inthecrack.com" || host.endsWith(".inthecrack.com");
    } catch {
      return false;
    }
  };

  const handleAddressSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    let target = urlInput.trim();
    if (!target.startsWith("http://") && !target.startsWith("https://")) {
      target = `https://${target}`;
    }

    if (isAllowedDomain(target)) {
      navigateContentUrl(target);
    } else {
      // Domain isolation triggered!
      const now = new Date().toLocaleTimeString();
      setBlockedAttempts((prev) => [{ url: target, timestamp: now }, ...prev]);
      setIsIframeBlocked(true);
    }
  };

  // Keyboard shortcut listener (including Boss Key Panic shortcuts: Alt+B and Ctrl+Shift+Space)
  useEffect(() => {
    const handleKeyDown = (e: KeyboardEvent) => {
      const isAltB = e.altKey && (e.key === "b" || e.key === "B");
      const isCtrlShiftSpace = e.ctrlKey && e.shiftKey && (e.code === "Space" || e.key === " ");

      if (isAltB || isCtrlShiftSpace) {
        e.preventDefault();
        triggerBossKeyPanic();
      } else if (e.altKey && e.key === "ArrowLeft") {
        e.preventDefault();
        handleNavBack();
      } else if (e.altKey && e.key === "ArrowRight") {
        e.preventDefault();
        handleNavForward();
      } else if (e.key === "F5" || (e.ctrlKey && e.key === "r")) {
        e.preventDefault();
        handleNavReload();
      } else if (e.altKey && e.key === "Home") {
        e.preventDefault();
        handleNavHome();
      }
    };

    window.addEventListener("keydown", handleKeyDown);
    return () => window.removeEventListener("keydown", handleKeyDown);
  }, [handleNavBack, handleNavForward, handleNavReload, handleNavHome, triggerBossKeyPanic]);

  return (
    <div className={`app-container ${theme}-theme ${isMaximized ? "maximized" : ""}`}>
      {/* Custom React Titlebar / Toolbar */}
      <header className="titlebar" data-tauri-drag-region>
        {/* App Branding & Logo */}
        <div className="titlebar-left" data-tauri-drag-region>
          <div className="app-brand" data-tauri-drag-region>
            <span className="brand-badge">ITC</span>
            <span className="brand-title">ITC Desktop</span>
          </div>

          {/* Navigation Controls */}
          <div className="nav-controls">
            <button
              className="nav-btn"
              onClick={handleNavBack}
              title="Back (Alt+Left)"
              aria-label="Back"
            >
              <ChevronLeft size={16} />
            </button>
            <button
              className="nav-btn"
              onClick={handleNavForward}
              title="Forward (Alt+Right)"
              aria-label="Forward"
            >
              <ChevronRight size={16} />
            </button>
            <button
              className={`nav-btn ${isNavigating ? "spinning" : ""}`}
              onClick={handleNavReload}
              title="Reload (F5 / Ctrl+R)"
              aria-label="Reload"
            >
              <RotateCw size={15} />
            </button>
            <button
              className="nav-btn"
              onClick={handleNavHome}
              title="Home (Alt+Home)"
              aria-label="Home"
            >
              <Home size={15} />
            </button>
          </div>
        </div>

        {/* Address Bar & Security Guard */}
        <div className="titlebar-center" data-tauri-drag-region>
          <form className="address-bar-form" onSubmit={handleAddressSubmit}>
            <div className="address-bar">
              <span
                className={`security-badge ${isAllowedDomain(currentUrl) ? "secure" : "warning"}`}
                title="Strict Domain Guard Active: *.inthecrack.com"
              >
                <Lock size={12} />
              </span>
              <input
                type="text"
                className="address-input"
                value={urlInput}
                onChange={(e) => setUrlInput(e.target.value)}
                placeholder="https://inthecrack.com/"
                spellCheck={false}
              />
              <button
                type="button"
                className={`address-bookmark-btn ${isCurrentUrlBookmarked ? "bookmarked" : ""}`}
                onClick={toggleBookmarkCurrentUrl}
                title={isCurrentUrlBookmarked ? "Remove Bookmark" : "Bookmark this Page"}
              >
                <Bookmark
                  size={13}
                  fill={isCurrentUrlBookmarked ? "currentColor" : "none"}
                  className={isCurrentUrlBookmarked ? "icon-star-active" : "icon-star-muted"}
                />
              </button>

              <span className="domain-lock-tag" title="Domain Isolation Active">
                <ShieldCheck size={12} className="shield-icon" />
                <span className="tag-text">Domain Guard</span>
              </span>
            </div>
          </form>
        </div>

        {/* Action Tools & Window Controls */}
        <div className="titlebar-right">
          <button
            className={`action-btn ${bookmarks.length > 0 ? "has-bookmarks" : ""}`}
            onClick={() => setShowBookmarksDrawer(!showBookmarksDrawer)}
            title="View Saved Bookmarks"
          >
            <BookmarkCheck size={14} className={bookmarks.length > 0 ? "text-amber-400" : ""} />
            {bookmarks.length > 0 && <span className="badge-count amber-badge">{bookmarks.length}</span>}
          </button>

          <button
            className={`action-btn ${blockedAttempts.length > 0 ? "has-blocked" : ""}`}
            onClick={() => setShowDomainLog(!showDomainLog)}
            title="Domain Isolation & Guard Status"
          >
            <Ban size={14} />
            {blockedAttempts.length > 0 && (
              <span className="badge-count">{blockedAttempts.length}</span>
            )}
          </button>

          <button
            className={`action-btn ${isSafetyBlurActive ? "active-blur" : ""}`}
            onClick={toggleSafetyBlur}
            title={isSafetyBlurActive ? "Safety Blur Active (Click to Unblur)" : "Safety Blur Off (Click to Blur)"}
          >
            {isSafetyBlurActive ? <EyeOff size={14} className="text-amber-400" /> : <Eye size={14} />}
          </button>

          <button
            className={`action-btn ${isMuted ? "active-blur" : ""}`}
            onClick={toggleMute}
            title={isMuted ? "Audio Muted (Click to Unmute)" : "Mute Content Audio"}
          >
            {isMuted ? <VolumeX size={14} className="text-amber-400" /> : <Volume2 size={14} />}
          </button>

          <button
            className={`action-btn boss-key-btn ${isBossPanicActive ? "boss-active" : ""}`}
            onClick={isBossPanicActive ? restoreFromBossPanic : triggerBossKeyPanic}
            title={
              isBossPanicActive
                ? "Boss Key Panic Active — Click to Restore & Unmute"
                : "Boss Key Panic Mode (Alt+B or Ctrl+Shift+Space) — Blur, Mute & Minimize"
            }
          >
            <ZapOff size={14} />
          </button>

          <button
            className="action-btn theme-toggle-btn"
            onClick={toggleTheme}
            title={theme === "dark" ? "Switch to Light Theme" : "Switch to Dark Theme"}
          >
            {theme === "dark" ? <Sun size={14} className="icon-sun" /> : <Moon size={14} className="icon-moon" />}
          </button>

          <button
            className="action-btn"
            onClick={() => setShowSessionModal(!showSessionModal)}
            title="Persistent Session & Protection Info"
          >
            <Cookie size={14} />
          </button>

          <div className="mode-pill" title={isTauri ? "Tauri v2 Native Webview" : "Web Preview Mode"}>
            <Monitor size={12} />
            <span>{isTauri ? "Native App" : "Web Shell"}</span>
          </div>

          <div className="window-divider" />

          {/* Frameless Native Window Controls */}
          <div className="window-controls">
            <button
              className="win-btn win-minimize"
              onClick={handleMinimize}
              title="Minimize"
              aria-label="Minimize"
            >
              <Minus size={14} />
            </button>
            <button
              className="win-btn win-maximize"
              onClick={handleToggleMaximize}
              title={isMaximized ? "Restore" : "Maximize"}
              aria-label="Maximize"
            >
              {isMaximized ? <Copy size={12} /> : <Square size={12} />}
            </button>
            <button
              className="win-btn win-close"
              onClick={handleClose}
              title="Close"
              aria-label="Close"
            >
              <X size={14} />
            </button>
          </div>
        </div>
      </header>

      {/* Main Content Area */}
      <main className="content-container">
        {isTauri ? (
          /* In Native Tauri Multi-Webview, child webview 'content' renders directly below at y=40px */
          <div className="tauri-webview-placeholder">
            <div className="tauri-status-banner">
              <CheckCircle2 size={18} className="text-emerald-400" />
              <span>
                <strong>Tauri Multi-Webview Active</strong> — Content webview loading{" "}
                <code>{currentUrl}</code> with WebView2 persistent session store.
              </span>
            </div>
          </div>
        ) : (
          /* Web Preview / Shell Simulator */
          <div className="web-preview-shell">
            {!isAgeVerified ? (
              <div className="age-blocked-screen">
                <AlertTriangle size={52} className="age-blocked-icon" />
                <h2>Age Verification Required (18+)</h2>
                <p>
                  Access to <code>inthecrack.com</code> is restricted to adults aged 18 or older.
                  Please confirm your age to view content.
                </p>
                <div className="age-actions">
                  <button className="btn-primary" onClick={handleConfirmAge}>
                    <Check size={16} /> I am 18 or older - Enter Site
                  </button>
                  <button className="btn-secondary" onClick={() => setShowAgeGateModal(true)}>
                    Verify Age Policy
                  </button>
                </div>
              </div>
            ) : isIframeBlocked ? (
              <div className="blocked-domain-screen">
                <ShieldAlert size={48} className="blocked-icon" />
                <h2>Navigation Blocked by Domain Guard</h2>
                <p>
                  ITC Desktop strictly enforces top-level domain isolation. External domains and
                  popups outside <code>inthecrack.com</code> and <code>*.inthecrack.com</code> are
                  denied.
                </p>
                <div className="blocked-details">
                  <span>Attempted URL:</span>
                  <code>{urlInput}</code>
                </div>
                <button className="btn-primary" onClick={handleNavHome}>
                  Return to Home (inthecrack.com)
                </button>
              </div>
            ) : (
              <div className={`iframe-wrapper ${isSafetyBlurActive ? "safety-blur-active" : ""}`}>
                <iframe
                  key={iframeKey}
                  src={currentUrl}
                  title="In The Crack"
                  className="content-iframe"
                  sandbox="allow-scripts allow-same-origin allow-forms allow-popups-to-escape-sandbox"
                  onError={() => setIsIframeBlocked(true)}
                />

                {/* Safety Blur / Boss Key Panic Filter Overlay */}
                {isSafetyBlurActive && (
                  <div
                    className="safety-blur-overlay"
                    onClick={isBossPanicActive ? restoreFromBossPanic : toggleSafetyBlur}
                    title="Click to restore content"
                  >
                    <div className="safety-blur-card" onClick={(e) => e.stopPropagation()}>
                      <EyeOff size={28} className="blur-card-icon" />
                      <div className="blur-card-text">
                        <strong>
                          {isBossPanicActive
                            ? "Boss Key Panic Mode Active (Muted & Blurred)"
                            : "Safety Blur Filter Active"}
                        </strong>
                        <span>
                          {isBossPanicActive
                            ? "All media playback paused and muted • Press Alt+B or click Restore to resume"
                            : "Hover or click below to unblur content preview"}
                        </span>
                      </div>
                      <button
                        className="blur-toggle-btn"
                        onClick={isBossPanicActive ? restoreFromBossPanic : toggleSafetyBlur}
                      >
                        {isBossPanicActive ? "Restore & Unmute" : "Disable Blur"}
                      </button>
                    </div>
                  </div>
                )}

                {/* Quick Navigation Drawer / Overlay Controls */}
                <div className="quick-bar">
                  <span className="quick-label">
                    <Globe size={13} /> Allowed Domain: <strong>*.inthecrack.com</strong>
                  </span>

                  {/* Dedicated Search Input Field powered by https://api.inthecrack.com/ */}
                  <div className="quick-search-container" ref={searchContainerRef}>
                    <form className="quick-search-form" onSubmit={handleQuickSearch}>
                      <Search size={12} className="quick-search-icon" />
                      <input
                        type="text"
                        className="quick-search-input"
                        value={searchQuery}
                        onChange={(e) => {
                          setSearchQuery(e.target.value);
                          setShowSuggestions(true);
                          setActiveSuggestionIndex(-1);
                        }}
                        onFocus={() => setShowSuggestions(true)}
                        onKeyDown={handleSearchKeyDown}
                        placeholder="Search models, collections & clips via api.inthecrack.com..."
                      />
                      {apiCategories.length > 0 && (
                        <select
                          className="quick-search-category"
                          value={selectedCategoryId}
                          onChange={(e) => {
                            const nextCatId = Number(e.target.value);
                            setSelectedCategoryId(nextCatId);
                            setShowSuggestions(true);
                            setActiveSuggestionIndex(-1);
                          }}
                          title="Filter by Clip Category (api.inthecrack.com/Clip/categories)"
                        >
                          <option value={0}>All Categories</option>
                          {apiCategories.map((cat) => (
                            <option key={cat.id} value={cat.id}>
                              {cat.name}
                            </option>
                          ))}
                        </select>
                      )}
                      {isFetchingSuggestions && (
                        <Loader2 size={12} className="quick-search-spinner" />
                      )}
                      <button type="submit" className="quick-search-btn" title="Search via api.inthecrack.com">
                        Search
                      </button>
                    </form>

                    {showSuggestions && suggestions.length > 0 && (
                      <div className="search-suggestions-dropdown">
                        <div className="suggestions-header">
                          <div className="suggestions-header-left">
                            <TrendingUp size={11} className="header-icon" />
                            <span>
                              {searchQuery.trim()
                                ? "api.inthecrack.com Results"
                                : "Latest from api.inthecrack.com"}
                            </span>
                          </div>
                          <span className={`api-status-pill ${apiConnected ? "online" : "cached"}`}>
                            {apiConnected
                              ? `${apiCollections.length} cols • ${apiModels.length} models`
                              : "API Ready"}
                          </span>
                        </div>
                        <ul className="suggestions-list">
                          {suggestions.map((item, idx) => (
                            <li
                              key={item.id}
                              className={`suggestion-item ${idx === activeSuggestionIndex ? "active" : ""}`}
                              onClick={() => handleSelectSuggestion(item)}
                            >
                              <div className="suggestion-text">
                                <Sparkles size={11} className="sparkle-icon" />
                                <div className="suggestion-meta">
                                  <div className="suggestion-title-row">
                                    <span className={`suggestion-type-badge type-${item.type}`}>
                                      {item.type}
                                    </span>
                                    <span className="suggestion-title-label">{item.title}</span>
                                  </div>
                                  <span className="suggestion-subtitle">{item.subtitle}</span>
                                </div>
                              </div>
                              <ArrowUpRight size={11} className="arrow-icon" />
                            </li>
                          ))}
                        </ul>
                      </div>
                    )}
                  </div>

                  <div className="quick-links">
                    <button
                      type="button"
                      className="quick-chip"
                      onClick={() => navigateContentUrl("https://inthecrack.com/")}
                    >
                      Home Portal
                    </button>
                    <button
                      type="button"
                      className="quick-chip"
                      onClick={() => navigateContentUrl("https://inthecrack.com/collections")}
                    >
                      Collections
                    </button>
                    <button
                      type="button"
                      className="quick-chip"
                      onClick={() => navigateContentUrl("https://inthecrack.com/search")}
                    >
                      Clip Search
                    </button>
                  </div>
                </div>
              </div>
            )}
          </div>
        )}
      </main>

      {/* Domain Guard Blocking Log Drawer */}
      {showDomainLog && (
        <div className="modal-backdrop" onClick={() => setShowDomainLog(false)}>
          <div className="modal-panel" onClick={(e) => e.stopPropagation()}>
            <div className="modal-header">
              <div className="modal-title">
                <ShieldCheck size={18} className="text-amber-400" />
                <h3>Domain Isolation Guard & Activity Log</h3>
              </div>
              <button className="modal-close" onClick={() => setShowDomainLog(false)}>
                <X size={16} />
              </button>
            </div>
            <div className="modal-body">
              <div className="rule-box">
                <h4>Enforced Navigation Policies:</h4>
                <ul>
                  <li>
                    <CheckCircle2 size={14} className="icon-success" />
                    <strong>Allowed Hosts:</strong> <code>inthecrack.com</code>,{" "}
                    <code>www.inthecrack.com</code>, <code>*.inthecrack.com</code>
                  </li>
                  <li>
                    <Ban size={14} className="icon-deny" />
                    <strong>Blocked Requests:</strong> All 3rd party ad networks, external popups,
                    and cross-domain redirects are automatically denied via{" "}
                    <code>on_navigation</code> and <code>on_new_window</code> callbacks.
                  </li>
                </ul>
              </div>

              <div className="log-section">
                <h4>Blocked Navigation & Popup History ({blockedAttempts.length}):</h4>
                {blockedAttempts.length === 0 ? (
                  <p className="empty-log">No unauthorized external navigation attempts detected.</p>
                ) : (
                  <ul className="log-list">
                    {blockedAttempts.map((item, idx) => (
                      <li key={idx} className="log-item">
                        <span className="log-time">{item.timestamp}</span>
                        <code className="log-url">{item.url}</code>
                        <span className="log-badge">BLOCKED</span>
                      </li>
                    ))}
                  </ul>
                )}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* Persistent Session & Cookies Info Drawer */}
      {showSessionModal && (
        <div className="modal-backdrop" onClick={() => setShowSessionModal(false)}>
          <div className="modal-panel" onClick={(e) => e.stopPropagation()}>
            <div className="modal-header">
              <div className="modal-title">
                <Cookie size={18} className="text-blue-400" />
                <h3>Persistent Session & Protection Settings</h3>
              </div>
              <button className="modal-close" onClick={() => setShowSessionModal(false)}>
                <X size={16} />
              </button>
            </div>
            <div className="modal-body">
              <div className="info-card">
                <div className="info-item">
                  <strong>Interface Theme:</strong>
                  <div className="setting-actions">
                    <span className={`status-tag ${theme === "dark" ? "active" : "light-tag"}`}>
                      {theme === "dark" ? "Dark Mode" : "Light Mode"}
                    </span>
                    <button className="text-action-btn" onClick={toggleTheme}>
                      Switch to {theme === "dark" ? "Light" : "Dark"}
                    </button>
                  </div>
                </div>
                <div className="info-item">
                  <strong>Age Verification:</strong>
                  <div className="setting-actions">
                    <span className={`status-tag ${isAgeVerified ? "active" : "warning"}`}>
                      {isAgeVerified ? "18+ Confirmed" : "Unverified"}
                    </span>
                    <button className="text-action-btn" onClick={() => setShowAgeGateModal(true)}>
                      Re-verify
                    </button>
                  </div>
                </div>
                <div className="info-item">
                  <strong>Safety Blur Filter:</strong>
                  <div className="setting-actions">
                    <span className={`status-tag ${isSafetyBlurActive ? "warning" : "active"}`}>
                      {isSafetyBlurActive ? "Active" : "Disabled"}
                    </span>
                    <button className="text-action-btn" onClick={toggleSafetyBlur}>
                      {isSafetyBlurActive ? "Disable" : "Enable"}
                    </button>
                  </div>
                </div>
                <div className="info-item">
                  <strong>Boss Key Panic Mode:</strong>
                  <div className="setting-actions">
                    <code className="ua-code">Alt+B / Ctrl+Shift+Space</code>
                    <button
                      className="text-action-btn"
                      onClick={isBossPanicActive ? restoreFromBossPanic : triggerBossKeyPanic}
                    >
                      {isBossPanicActive ? "Restore" : "Trigger Panic"}
                    </button>
                  </div>
                </div>
                <div className="info-item">
                  <strong>Content Audio Mute:</strong>
                  <div className="setting-actions">
                    <span className={`status-tag ${isMuted ? "warning" : "active"}`}>
                      {isMuted ? "Muted" : "Unmuted"}
                    </span>
                    <button className="text-action-btn" onClick={toggleMute}>
                      {isMuted ? "Unmute" : "Mute"}
                    </button>
                  </div>
                </div>
                <div className="info-item">
                  <strong>Storage Path:</strong>
                  <code>AppData/Local/itc-desktop/webview-data</code>
                </div>
                <div className="info-item">
                  <strong>Incognito Mode:</strong>
                  <span className="status-tag active">Disabled (Persistent)</span>
                </div>
                <div className="info-item">
                  <strong>User-Agent:</strong>
                  <code className="ua-code">Standard Desktop Chrome / Edge WebView2</code>
                </div>
              </div>
              <p className="modal-desc">
                Your authentication state, HTTP-only cookies, and site preferences are stored
                persistently in WebView2 disk cache so you remain logged in across application
                restarts.
              </p>
            </div>
          </div>
        </div>
      )}

      {/* Saved Bookmarks Drawer / Popover Modal */}
      {showBookmarksDrawer && (
        <div className="modal-backdrop" onClick={() => setShowBookmarksDrawer(false)}>
          <div className="modal-panel bookmarks-panel" onClick={(e) => e.stopPropagation()}>
            <div className="modal-header">
              <div className="modal-title">
                <BookmarkCheck size={18} className="text-amber-400" />
                <h3>Saved Bookmarks ({bookmarks.length})</h3>
              </div>
              <button className="modal-close" onClick={() => setShowBookmarksDrawer(false)}>
                <X size={16} />
              </button>
            </div>
            <div className="modal-body">
              <div className="bookmarks-toolbar">
                <button
                  className={`btn-add-bookmark ${isCurrentUrlBookmarked ? "disabled" : ""}`}
                  onClick={toggleBookmarkCurrentUrl}
                  disabled={isCurrentUrlBookmarked}
                >
                  <Plus size={14} />
                  {isCurrentUrlBookmarked ? "Current Page Bookmarked" : "Bookmark Current Page"}
                </button>
                {bookmarks.length > 0 && (
                  <button className="btn-clear-bookmarks" onClick={clearAllBookmarks}>
                    Clear All
                  </button>
                )}
              </div>

              {bookmarks.length === 0 ? (
                <div className="empty-bookmarks">
                  <Bookmark size={32} className="empty-bookmark-icon" />
                  <p>No saved bookmarks yet.</p>
                  <span>Click the star icon in the address bar to bookmark any page.</span>
                </div>
              ) : (
                <ul className="bookmarks-list">
                  {bookmarks.map((item) => (
                    <li key={item.id} className="bookmark-item">
                      <div className="bookmark-info" onClick={() => handleNavigateBookmark(item.url)}>
                        <div className="bookmark-title-row">
                          <strong className="bookmark-title">{item.title}</strong>
                          <span className="bookmark-date">{item.addedAt}</span>
                        </div>
                        <code className="bookmark-url">{item.url}</code>
                      </div>
                      <div className="bookmark-actions">
                        <button
                          className="btn-icon-danger"
                          onClick={() => removeBookmark(item.id)}
                          title="Delete Bookmark"
                        >
                          <Trash2 size={13} />
                        </button>
                      </div>
                    </li>
                  ))}
                </ul>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Age Gate 18+ Verification Modal */}
      {showAgeGateModal && (
        <div className="modal-backdrop age-gate-backdrop">
          <div className="modal-panel age-gate-panel">
            <div className="age-gate-header">
              <AlertTriangle size={32} className="age-gate-warning-icon" />
              <h3>Age Verification Required (18+)</h3>
            </div>
            <div className="age-gate-body">
              <p className="age-gate-text">
                This application provides direct access to <strong>inthecrack.com</strong>, which contains adult material intended strictly for mature audiences aged 18 or older.
              </p>
              <p className="age-gate-subtext">
                By clicking <strong>"I am 18 or older"</strong>, you certify that you are at least 18 years of age (or legal age of majority) and consent to viewing adult material.
              </p>

              <div className="age-gate-buttons">
                <button className="btn-age-confirm" onClick={handleConfirmAge}>
                  <Check size={16} /> I am 18 or older — Enter Site
                </button>
                <button className="btn-age-decline" onClick={handleDeclineAge}>
                  I am under 18 — Exit
                </button>
              </div>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
