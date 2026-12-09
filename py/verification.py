# design a verigication by python

# function
# check the output is right or not, compare with the expect value
# check the overflow or underflow is right
# check the data in .txt (maybe can conmbine with verilog module in the future)

import collections

# check the txt file


def check_file(file_path):
    data_lines = []
    with open(file_path, "r") as f:
        for line in f:
            data = [line.strip() for line in line.split("|")]
            if len(data) != 10 or data[0].isalpha():
                continue
            else:
                mydict = {
                    "time": data[0],
                    "ct": data[1],
                    "wt_p": data[2],
                    "rd_p": data[3],
                    "din": data[4],
                    "dout": data[5],
                    "full": data[6],
                    "empty": data[7],
                    "wt_en": data[8],
                    "rd_en": data[9]
                }
                data_lines.append(mydict)
    return data_lines


def check_fifo_data(data_lines):
    fifo_queue = collections.deque([])
    errors = []
    output = []

    for i in range(len(data_lines)):
        time = data_lines[i]["time"]
        count = data_lines[i]["ct"]
        write_p = data_lines[i]["wt_p"]
        read_p = data_lines[i]["rd_p"]
        data_in = data_lines[i]["din"]
        data_out = data_lines[i]["dout"]
        full = data_lines[i]["full"]
        empty = data_lines[i]["empty"]
        write_en = data_lines[i]["wt_en"]
        read_en = data_lines[i]["rd_en"]

        print(f"time: {time}, write_p: {write_p}, read_p: {read_p}, "
              f"din: {data_in}, dout: {data_out},wt_en: {write_en},rd_en: {read_en}, queue: {list(fifo_queue)}")
        try:
            if write_en == "1":
                fifo_queue.append(data_lines[i+1]["din"])
            if data_lines[i-1]["rd_en"] == "1":
                if fifo_queue:
                    expect = fifo_queue.popleft()
                    if data_out != expect:
                        errors.append(
                            f"Error! Mismatch at time: {time}, expect: {expect}, dout: {data_out}")
                    else:
                        output.append(f"PASS! time: {time}, dout: {data_out}")
                else:
                    errors.append(
                        f"Underflow! No data can read when time: {time}, but read enable")
        except:
            continue

    if errors:
        for err in errors:
            print(err)
    else:
        print("---All pass---")
        for out in output:
            print(out)
    return output


fifo_data1 = check_file("fifo_py1.txt")

check_fifo_data(fifo_data1)
