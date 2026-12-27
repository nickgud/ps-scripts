Базовая структура папок репозитория

папка `logs/` создастся сама при первом запуске любого скрипта, а `config.local.json` не улетит в Git благодаря `.gitignore`
```
ps-scripts/
├── config/
│   ├── config.example.json   # Шаблон настроек (хранится в GitHub)
│   └── config.local.json     # Реальные IP и учётки (в .gitignore)
├── modules/
│   ├── Logger.psm1           # Общая функция логирования для всех скриптов
│   └── Notifier.psm1         # Реальные IP и учётки (в .gitignore)
├── scripts/
│   └── Get-RemoteHealth.ps1  # Рабочий скрипт
├── logs/                     # Логи работы (в .gitignore)
├── .gitignore
└── README.md
```