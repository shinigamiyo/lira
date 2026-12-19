# Lira

Программный код Lira, включая сайт, распространяется по лицензии MIT (см. LICENSE). Название и фирменная символика не дают права выдавать другую сборку за официальную. Иллюстрации, пиксельный персонаж и знак можно воспроизводить в составе Lira, её сборок, документации и форков с указанием проекта. Для использования персонажа или знака как бренда другого продукта нужно отдельное разрешение правообладателя.

## Распознавание

- [sherpa-onnx v2.0.4](https://github.com/k2-fsa/sherpa-onnx/tree/v2.0.4), Apache-2.0. Файл api.h соответствует sherpa-onnx/c-api/c-api.h, Copyright (c) 2023 Xiaomi Corporation. Сборка использует официальные библиотеки для macOS arm64 без синтеза речи.
- [ONNX Runtime 1.28.2](https://github.com/microsoft/onnxruntime/tree/v1.28.2), MIT, Microsoft Corporation. Сторонние уведомления включены в onnxruntime-ThirdPartyNotices.txt.
- Тексты лицензий поставляются в ThirdParty и внутри приложения в Contents/Resources/Licenses. Уведомления для зависимостей sherpa-onnx приведены в sherpa-onnx-dependencies.txt. Для Eigen доступен [исходный код версии 5.0.1](https://gitlab.com/libeigen/eigen/-/tree/5.0.1) под MPL-2.0.

## Сайт и встроенное демо

Тексты лицензий Onest, Press Start 2P, Lucide, Motion, Embla и вспомогательных библиотек находятся в web/public/assets/Onest-LICENSE.txt и web/public/assets/licenses.txt. Файлы лицензий включены в приложение. Панорамы подготовлены с помощью GPT Image.

## Модели

Файлы моделей не входят в репозиторий и DMG. Каждая модель имеет отдельные условия. Адреса репозиториев и ревизии для загрузки приведены в Models.json. Каталог использует конвертации sherpa-onnx с Hugging Face для [Parakeet](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) и [Whisper](https://github.com/openai/whisper). За совместимость с уже установленными моделями благодарим [OpenBot](https://github.com/openbot-hub/openbot).
