const numFix = num => num < 10 ? '0' + num : String(num);

export const decodeName = (str = '') => {
    if (!str) return '';
    try {
        return new DOMParser().parseFromString(str, 'text/html').body.textContent;
    } catch (e) {
        return String(str);
    }
};

export const sizeFormate = size => {
    if (!size) return '0 B';
    const units = ['B', 'KiB', 'MiB', 'GiB', 'TiB'];
    const number = Math.floor(Math.log(size) / Math.log(1024));
    return `${(size / Math.pow(1024, Math.floor(number))).toFixed(2)} ${units[number]}`;
};

export const formatPlayTime = time => {
    const m = Math.trunc(time / 60);
    const s = Math.trunc(time % 60);
    return m == 0 && s == 0 ? '--/--' : numFix(m) + ':' + numFix(s);
};

export const formatPlayTime2 = time => {
    const m = Math.trunc(time / 60);
    const s = Math.trunc(time % 60);
    return numFix(m) + ':' + numFix(s);
};

export const dateFormat = (time, format = 'Y-M-D H:m:S') => {
    const date = new Date(time);
    const map = {
        Y: date.getFullYear(),
        M: numFix(date.getMonth() + 1),
        D: numFix(date.getDate()),
        H: numFix(date.getHours()),
        m: numFix(date.getMinutes()),
        S: numFix(date.getSeconds())
    };
    return format.replace(/[YMDHmS]/g, key => map[key]);
};

export const formatPlayCount = num => {
    if (num > 100000000) return `${Math.trunc(num / 10000000) / 10}亿`;
    if (num > 10000) return `${Math.trunc(num / 1000) / 10}万`;
    return String(num);
};