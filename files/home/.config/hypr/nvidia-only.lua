-- NVIDIA ONLY (2026-12-05): the Intel HD 530 is banned on this laptop. Loaded after
-- Omarchy's defaults so these win over default/hypr/nvidia.lua (which sets
-- NVD_BACKEND=egl for Pascal; the nvidia-vaapi-driver README says egl is broken on
-- driver 525+). Same values as ~/.config/uwsm/env-hyprland.
hl.env("NVD_BACKEND", "direct")
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("VK_DRIVER_FILES", "/usr/share/vulkan/icd.d/nvidia_icd.json")
hl.env("VK_ICD_FILENAMES", "/usr/share/vulkan/icd.d/nvidia_icd.json")
